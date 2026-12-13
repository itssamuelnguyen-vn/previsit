# ADR-0009: Email through Resend's HTTP API

- Status: Accepted
- Date: 2026-12-12

## Context

The app sends three emails (BR-007, BR-008, password reset): the sign-up confirmation, "already registered" and the
password reset link. Production runs on Render Free (ADR-0008), which blocks outgoing SMTP (ports 25, 465 and 587),
so Action Mailer's SMTP delivery cannot work. Mail goes out in a Sidekiq job, and production runs **one** Sidekiq
thread inside Puma: a call that hangs holds up the AI summaries queued behind it. A job can run twice (a retry after
a timeout, or a job put back in Redis at shutdown), and the same email must not arrive twice. The owner chose
Resend (free tier) and bought `previsit.io.vn`; its DNS is on Cloudflare.

## Decision

1. **The official `resend` gem, `~> 1.23`** (owner, 2026-12-12). It registers `delivery_method :resend` for Action
   Mailer and passes an idempotency key to the API. It brings `httparty` (and `base64`).
2. **Time limits.** The gem calls `HTTParty.post` and sets no timeout, so `Net::HTTP`'s 60 s would apply. HTTParty's
   top-level calls take their defaults from `HTTParty::Basement`: open 5 s, read 10 s, write 10 s
   (`config/initializers/resend.rb`). `resend` is the only gem in `Gemfile.lock` that uses HTTParty, so nothing else
   changes. A spec points the gem at a local socket that never answers and checks it gives up.
3. **One way to send: `ApplicationMailer.deliver_later_once(action, record)`.** Always `deliver_later` (a job, never
   inside the request). It makes a `send_id` (UUID) once and stores it in the job's arguments, so every retry of the
   job builds the same idempotency key, `<mailer>/<action>/<record>-<id>/<send_id>`, for example
   `passwords_mailer/reset/user-42/<uuid>`. Resend keeps a key for 24 hours and sends the email once. A second, wanted
   email (the confirmation sent again at sign in) gets a new `send_id`. No email address in the key (BR-061). A spec
   fails if any other file in `app/` calls `deliver_later` or `deliver_now`.
4. **A sending subdomain.** From `PreVisit <no-reply@mail.previsit.io.vn>` (`MAILER_FROM` overrides it), as Resend
   recommends: the sending reputation stays apart from the web domain. Region: Tokyo (`ap-northeast-1`), the nearest
   of Resend's four to Vietnam. The personal Gmail address that was the default sender is gone.
5. **No key, no crash.** With no `RESEND_API_KEY`, production uses `:resend_not_configured`: each email is dropped with
   a warning naming the mailer and action, never the address (`Email not sent: RESEND_API_KEY is not set
   (registrations_mailer#confirmation)`), and the job does not fail, so Sidekiq does not try it 25 times. A warning
   at boot says so too, like `GEMINI_API_KEY`.
6. **No address in the log at info level.** Rails 8.1 logs a delivery, and the whole message, only at debug
   (`ActionMailer::LogSubscriber`); the job's lines show GlobalIDs. Production logs at info. A spec checks it.
7. **The key on the host only**, a **sending-only** key restricted to `mail.previsit.io.vn`, typed in the Render
   dashboard by the owner (`sync: false` in `render.yaml`), never in Git.
8. **The custom domain.** `APP_URL=https://previsit.io.vn`. Render's own `previsit-18hg.onrender.com` and `www` lead
   there with a 301 (`config/canonical_host.rb`), built from `APP_URL`, never from a header; `/up` is left alone for
   the health check. Every other host is still refused by `config.hosts`.

## Consequences

- Links in emails use `APP_URL` (`default_url_options`), so they follow the domain once `APP_URL` is set.
- A failed send (Resend down, a 5xx) fails the job and Sidekiq retries it with Rails' default for mail jobs; Key
  Value Free can lose a waiting retry at a restart (ADR-0008). The person can ask again: the confirmation is sent
  again at sign in, and the reset form can be used again.
- `HTTParty::Basement`'s limits are global: a gem added later that uses HTTParty's top-level calls gets them too.
- The proxy chain with the owner's own Cloudflare in front: only Cloudflare edges and Render's private proxies stand
  between the visitor and Rails, all trusted (ADR-0008), so `remote_ip` should stay the visitor's: checked after the
  switch with `script/check_rate_limits.sh` and the IP after "for" in the log.

## Alternatives considered

- **Our own delivery method on `Net::HTTP`** (about 40 lines, no new gem): more code to review for the same API.
- **SMTP through Resend**: blocked on Render Free.
- **An idempotency key from the email and the record only** (no `send_id`): the confirmation sent again within 24
  hours would be swallowed by Resend as a repeat.
