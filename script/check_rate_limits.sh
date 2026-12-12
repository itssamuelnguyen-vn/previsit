#!/usr/bin/env bash
# Checks on a running app that the rate limits keyed by IP refuse the 11th try within 3 minutes (ADR-0008):
# sign in, sign up, password reset, demo sign in. Run it from your own machine, never from a shared network:
# afterwards your IP is refused on these four forms for 3 minutes.
#
#   script/check_rate_limits.sh https://previsit-18hg.onrender.com
#
# Needs no secret and creates nothing: a wrong password for an @example.com address, a sign-up whose two passwords
# differ (refused before any account is made), a reset for an address with no account. The demo sign in, when it is
# on, signs in the demo patient: harmless. Each limit is shared by everyone at one IP, so run it when nobody else
# at your IP is testing the same app.
set -euo pipefail

base="${1:?usage: $0 https://app.example}"
jar="$(mktemp)"
trap 'rm -f "$jar"' EXIT
failed=0

token() { # a fresh CSRF token for the session cookie in $jar
  curl -s -c "$jar" -b "$jar" "$base/en/session/new" | grep -o 'name="csrf-token" content="[^"]*"' | sed 's/.*content="//;s/"$//'
}

# $1 name, $2 path, $3 the form the rate limit sends a refused try back to; the rest are curl form arguments.
# The 11th try must be that redirect, and none of the first 10. A fresh CSRF token before every try: Rails checks it
# before the rate limit, so a try with a stale token (the demo sign in starts a new session) would not be counted.
check() {
  local name="$1" path="$2" form="$3"; shift 3
  local refused="302 $base$form" codes=() result try
  for try in $(seq 1 11); do
    # "{n}" in a form argument becomes the try's number: the sign up needs a new email each time, or its per-email
    # limit (5 an hour) refuses first.
    result="$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' -c "$jar" -b "$jar" -X POST "$base$path" \
      --data-urlencode "authenticity_token=$(token)" "${@//\{n\}/$try}")"
    codes+=("$result")
  done
  local first_ten; first_ten="$(printf '%s\n' "${codes[@]:0:10}" | cut -d' ' -f1 | tr '\n' ' ')"
  if [[ "${codes[10]}" == "$refused" ]] && ! printf '%s\n' "${codes[@]:0:10}" | grep -qxF "$refused"; then
    echo "PASS $name: try 11 refused (302 to $form); tries 1-10: $first_ten"
  else
    echo "FAIL $name: tries 1-10: $first_ten; try 11: ${codes[10]}"
    failed=1
  fi
}

check "sign in" /en/session /en/session/new \
  --data-urlencode "email_address=ratelimit-check@example.com" --data-urlencode "password=wrong-pass-123"
check "sign up" /en/registration /en/registration/new \
  --data-urlencode "user[email_address]=ratelimit-check-{n}@example.com" \
  --data-urlencode "user[password]=wrong-pass-123" --data-urlencode "user[password_confirmation]=other-pass-456"
check "password reset" /en/passwords /en/passwords/new --data-urlencode "email_address=ratelimit-check@example.com"
if curl -s "$base/en" | grep -q '/demo_login/'; then
  check "demo sign in" /en/demo_login/patient /en/session/new
else
  echo "SKIP demo sign in: DEMO_LOGIN is off"
fi

exit "$failed"
