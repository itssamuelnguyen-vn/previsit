# PreVisit — Release process

| | |
|---|---|
| **Status** | Agreed 2026-12-07. `main` was created at the first release, `v0.1.0` (2026-12-10). |
| **Related** | [STATUS.md](STATUS.md) (milestones), GitHub rulesets `protect-develop`, `protect-main`, `protect-release-tags` |

## Branches

| Branch | Role | Protection (ruleset) |
|---|---|---|
| `develop` | Default branch. Every feature, fix and docs PR goes here. | `protect-develop`: no deletion, no force push, PR required, checks `test`, `lint`, `scan_js`, `scan_ruby`, linear history |
| `main` | Released code only. Deploys come from here from `v1.0.0` on (see Deploys). | `protect-main`: no deletion, no force push, PR required, the same 4 checks, **merge commits only** |
| tags `v*` | One tag per release, for example `v0.1.0` | `protect-release-tags`: a tag cannot be deleted or moved |

**Why merge commits on `main`:** GitHub's "Squash" and "Rebase and merge" create new commits with new SHAs.
Then `main` and `develop` would no longer share history, and every release PR would show old commits again.
A merge commit keeps the commits of `develop` as they are, and the merge commit marks the release.
`main` does not require linear history for this reason.

## Versions

[Semantic Versioning](https://semver.org): `vMAJOR.MINOR.PATCH`. The minor version follows the milestones:

| Version | Milestone (STATUS.md) |
|---|---|
| `v0.1.0` | Accounts, roles, slots, booking with no double booking |
| `v0.2.0` | Intake form, AI pre-visit summary with Sidekiq |
| `v1.0.0` | Deployed, README, demo accounts |
| `v0.x.y` | A hotfix on a released version |

## Release steps

1. All PRs for the milestone are merged into `develop`, and CI on `develop` is green.
2. **First release only** (done for v0.1.0 on 2026-12-10): create `main` from the repository's **first commit**,
   not from `develop`:
   `gh api -X POST repos/itssamuelnguyen-vn/previsit/git/refs -f ref=refs/heads/main -f sha=$(git rev-list --max-parents=0 origin/develop)`
   A `main` equal to `develop` would leave the release PR with no commits, and GitHub refuses an empty PR. From
   the first commit, the release PR holds the whole milestone and its merge commit marks the release.
3. Open the release PR: `gh pr create -B main -H develop -t "Release v0.1.0"`. The body lists the PRs in the release.
4. Wait for the 4 checks, then merge with a **merge commit** (`gh pr merge <number> --merge`).
5. Tag and publish on the merge commit, with an **annotated** tag (`gh release create` alone would make a
   lightweight tag, as it did for `v0.1.0`):
   ```bash
   git fetch origin main
   git tag -a v0.2.0 -m "v0.2.0" <merge commit on main>
   git push origin v0.2.0
   gh release create v0.2.0 --verify-tag --title "v0.2.0" --notes-file <notes>
   ```
   The notes start with a short summary of the features, then list the PRs. They say **who checked the app in the
   browser** (the owner, or the advisor on the owner's behalf), in English and Vietnamese, and **on which date**,
   and list the known limitations (manual checks the owner moved to the PRD "Later" list). Check afterwards:
   `git cat-file -t v0.2.0` prints `tag`, and `git rev-list -n1 v0.2.0` is the merge commit.
6. Update `STATUS.md` (Done: the release) in the next PR to `develop`.

## Production checks

Run before every release and after any change to proxies, the cache or the host (ADR-0008):

1. **Cloudflare's ranges.** Compare `config/cloudflare_ips.rb` with https://www.cloudflare.com/ips-v4 and
   https://www.cloudflare.com/ips-v6; on a difference, update the list and `FETCHED_ON` in a PR.
2. **Rate limits.** From your own machine (afterwards your IP is refused on these forms for 3 minutes):
   `script/check_rate_limits.sh https://previsit.io.vn`. It sends 11 tries to sign in, sign up,
   password reset and demo sign in; each line must say `PASS` (the 11th try refused, none of the first 10). It needs
   no secret and creates no account.
3. **The Render log** for the time of the check: no `ProductionCache` line (the cache failed and the limits were
   open) and no `ForwardedForWarning` line (a request named its own IP).

## Before sharing a link

Render Free puts the web service to sleep after 15 minutes with no visit (ADR-0008). While it wakes up, Render
answers with its own waiting page ("APPLICATION LOADING") and with a `robots.txt` that disallows everything, not the
app's (owner, 2026-12-13). A link preview bot (LinkedIn, Facebook, Zalo) that comes at that moment can save a wrong
preview: that waiting page as the title, no description, no image. The app's own tags (PRD F-08: title,
description, Open Graph with `public/icon.png`) are only seen once it is awake.

Before posting the link, or after a wrong preview:

1. Open https://previsit.io.vn and wait until the app's home page is shown (the first visit can take about a minute).
2. Paste the link into LinkedIn Post Inspector (https://www.linkedin.com/post-inspector/) to make LinkedIn read the
   page again. It should show "PreVisit · Book a visit, send your symptoms first" (or the Vietnamese title for
   `/vi`), the description and the PreVisit logo. Facebook has the same kind of tool (Sharing Debugger).
3. Post the link within the next few minutes, while the app is still awake.

## Credentials

API keys never go to Git, **not even encrypted**: the repository will be public. (Owner's rule, 2026-12-10.)

- **Development.** Each developer keeps their keys in `config/credentials/development.yml.enc`, with its key
  `config/credentials/development.key`. Both are in `.gitignore`. When the file exists, Rails reads it instead of
  `config/credentials.yml.enc` in development. Create or edit it **in your own terminal**, not through an AI
  assistant:

  ```bash
  EDITOR="code --wait" bin/rails credentials:edit --environment development
  ```

  Then add, for the AI summary (v0.2):

  ```yaml
  gemini:
    api_key: ...
  ```

  Check it without printing it:
  `bin/rails runner 'puts Rails.application.credentials.dig(:gemini, :api_key).present?'`. Restart `bin/dev`
  (the web server and Sidekiq read credentials at boot).
- **Test and CI.** No key: no spec calls the LLM (`CLAUDE.md`).
- **Demo sign in (`DEMO_LOGIN`).** The "Try as a patient / doctor" buttons sign in the seeded `patient1` and
  `doctor1` with one click, no password. On by default in development; off in test and production unless
  `DEMO_LOGIN=1`. Off, the route does not exist (404). Turn it on only for a public demo with fake data (BR-060).
- **Production (ADR-0008, ADR-0009).** `DATABASE_URL`, `GEMINI_API_KEY`, `DEMO_PASSWORD` and `RESEND_API_KEY` (a
  sending-only key restricted to `mail.previsit.io.vn`) are typed in the Render dashboard (`sync: false` in
  `render.yaml`); `SECRET_KEY_BASE` is generated by Render; `DEMO_LOGIN=1` and `SEED_DEMO=1` are set in
  `render.yaml`. `APP_URL=https://previsit.io.vn` is added in the dashboard once the custom domain is verified (M4);
  until then the app uses Render's own address (`RENDER_EXTERNAL_URL`), which afterwards redirects to `APP_URL`.
  Without `RESEND_API_KEY` the app starts and every email is dropped with a warning in the log. Without
  `GEMINI_API_KEY` the app starts, logs a warning, and every summary fails with `not_configured`.
- **The nightly reset (BR-064, `.github/workflows/demo-reset.yml`).** Two GitHub Actions secrets (Settings, Secrets
  and variables, Actions), typed by the owner: `DEMO_RESET_DATABASE_URL`, Neon's **direct** connection string, the
  same database as `DATABASE_URL` on Render; and `DEMO_PASSWORD`. The workflow needs no other secret:
  `SECRET_KEY_BASE_DUMMY=1` (it makes no cookie or token), no Redis, no API key.
- **`DEMO_PASSWORD` lives in two places: Render and GitHub. Change both, with the same value.** The seeds give it to
  the demo accounts when they create them, and never update an existing account. Render's value is used at boot,
  where the seeds only add missing accounts; GitHub's is used by the nightly reset, which creates every demo account
  again. With two different values, the demo password changes every night. After a change, run the reset by hand
  (Actions, "Nightly demo reset", "Run workflow") so the demo accounts get the new one at once.
- `config/credentials.yml.enc` stays as generated (it holds `secret_key_base`); do not add API keys to it.

## Secret scan

The repository is public, so its **whole history** is public too. Scan it with
[gitleaks](https://github.com/gitleaks/gitleaks) before every release and after any doubt about a key. Install the
binary from the official GitHub release and check it against the release's `checksums.txt`; `.gitleaks.toml` adds
one allowlist to the default rules (the spec fixture password).

```bash
git fetch --all --tags
gitleaks git --log-opts="--all -m" --redact .   # every commit of every branch and tag, merges included
```

`no leaks found` is the expected result. `-m` matters: gitleaks runs `git log -p`, which shows no diff for a merge
commit, so without it the release merges on `main` are skipped. Also check by **file name**, because a Rails key
file is 32 hex characters that gitleaks may not see as a secret; every path ever touched, any status (a rename
too), merges included:
`git log --all -m --name-only --format= | sort -u | grep -E '\.key$|(^|/)\.env|credentials/|master\.key'`
must print nothing. If a real key shows up: **stop**, rotate the key at its provider first, then decide with the
owner whether to rewrite history (release tags cannot be moved, ruleset `protect-release-tags`).

First full scan: 2026-12-11, gitleaks 8.30.1, every branch and tag: no leaks (74 findings before the allowlist,
all the spec fixture password `fixture-pass-123`); no key or `.env` file ever committed. The first run scanned 71
commits, not 73: the two release merges (#46, #59) were skipped, as said above. Run again with `-m`: 73 commits,
no leaks (the merges add no change of their own: their combined diff is empty).

Scan of 2026-12-13 (before `v1.0.0`), gitleaks 8.30.1, 110 commits: 4 findings, all `wrong-pass-123`, the wrong
password that `script/check_rate_limits.sh` and its spec send on purpose (added 2026-12-12). Allowlisted in
`.gitleaks.toml` for those two files only; then no leaks. The file-name check printed nothing.

## Deploys

Render deploys the branch named in `render.yaml` (`branch:`), and only after GitHub's checks pass on the new commit
(`autoDeployTrigger: checksPass`; no checks, or one failed, means no deploy). CI (`.github/workflows/ci.yml`) runs on
every pull request and on every **push to `main` and `develop`**, so a release merge commit on `main` gets its own
checks (checked 2026-12-13: the `v0.1.0` and `v0.2.0` merges each have a green CI run on `main`). Keep `main` in
`on: push: branches`, or Render never deploys a release.

- **Until `v1.0.0`: `develop`.** `main` holds `v0.2.0`, which has no production config (PR #62). The first deploys
  (M3 onward) come from `develop`, so every merged PR goes live once CI is green.
- **At `v1.0.0`: `main`.** Both the **Blueprint** and the **`previsit` service** must follow `main`, and the nightly
  reset must check out `main` (the code the reset runs must be the code Render runs).

**Switching to `main` at `v1.0.0`, in this order** (checked 2026-12-13). Two facts set the order:

- The repository's **default branch is `develop`**, and GitHub runs a scheduled workflow only from the default
  branch's copy of the file. So the nightly reset always runs `develop`'s `demo-reset.yml`; its `ref:` only says
  which code it checks out. `ref: main` must therefore be committed **on `develop`**. Until then the reset keeps
  running with `ref: develop`, as it does tonight.
- Render's Blueprint follows `develop` today, and with **Auto Sync** on, Render applies every `render.yaml` change
  pushed to that branch and redeploys the services it touches. A `branch: main` merged into `develop` would at once
  move the service to `main`, which still holds `v0.2.0` (no production config) until the release merge.

1. Render dashboard, the Blueprint's **Settings**: set **Auto Sync** to **No**.
2. A PR into `develop` sets `branch: main` in `render.yaml` and `ref: main` in `.github/workflows/demo-reset.yml`.
   Merge it when CI is green. Nothing moves yet: the Blueprint is not synced, and the service still deploys
   `develop` (the same code, a harmless redeploy).
3. The release PR (`develop` → `main`), merge commit, as in "Release steps". Do steps 2 to 5 well before 03:17
   Vietnam time: between step 2 and step 3, a reset would check out `main` (`v0.2.0`, no `demo:reset` task) and
   fail without changing anything.
4. Render dashboard: the Blueprint's branch → `main`; the `previsit` service, Settings, **Branch** → `main`. Then
   **Manual sync** on the Blueprint page, and check that the deploy of the release merge commit is live
   (`https://previsit.io.vn/up` answers 200, the Events tab names the merge commit).
5. Set **Auto Sync** back to **Yes**: from now on the Blueprint reads `render.yaml` from `main`.
6. The next morning: Actions, "Nightly demo reset", the 03:17 run checked out `main` and passed.

**Exception for M3 (owner, 2026-12-12).** The PR of the first deploy is merged when CI is green, without waiting for
the advisor's check in the browser: there is nothing to check until it is deployed. The advisor then checks
production; anything found is fixed by a following PR. Every other PR keeps the usual rule (advisor first).

## Hotfix

1. Branch from `main`: `git switch -c fix/<name> origin/main`.
2. PR into `main` (merge commit), then tag the patch version, for example `v0.1.1`.
3. Open a second PR with the same fix into `develop`, so the next release keeps it.
