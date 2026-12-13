# PreVisit

A small clinic web app: a patient books a 30-minute visit and fills in a symptom form, and the doctor gets a short
AI **pre-visit summary** before the visit. The AI only restates what the patient wrote; it never diagnoses.
English and Vietnamese. Fake data only.

**Live demo: [previsit.io.vn](https://previsit.io.vn)**

> Free-tier demo: the first visit may take up to a minute to wake up.

**Try it in one click:** on the home page, press **Try as a patient** (book a time, fill in the form) or **Try as a
doctor** (open the schedule and read the summaries). No sign-up and no password needed. The demo data is reset every
night.

![Booking page: choose a doctor, a day and a time; the patient's account menu in the header](docs/screenshots/1-book.png)
*Booking a visit. Demo data.*

## Features

- **Booking with no double booking.** 30-minute slots, a 7-day strip, at most 3 upcoming visits per patient, online
  cancellation up to 2 hours before. Two patients pressing "Book" at the same moment cannot both get the slot.
- **Intake form.** Main symptom, when it started, how bad it is, medicines, allergies, and the patient's own story.
  Words like "chest pain" or "khó thở" (with or without accents) mark the visit **Urgent** and tell the patient to
  call 115.
- **AI pre-visit summary.** A background job sends only the patient's own words to Gemini and saves 1 to 4 short
  points. Failed calls are retried; the doctor can press "Try again". Every summary is labelled as AI, not a
  diagnosis.
- **Doctor's schedule.** A week grid: open or close a time in one click, see each visit's form and summary state.
- **Accounts.** Sign up with email confirmation that does not reveal who has an account, password reset, a
  show/hide password button, an Account page.
- **English and Vietnamese** everywhere, pages and emails, with the language in the URL (`/en`, `/vi`).

## Screenshots

![The intake form, filled in by the patient before the visit](docs/screenshots/2-intake-form.png)
*The patient's form before the visit. Demo data.*

![The doctor's appointment page: the pre-visit summary next to the patient's answers](docs/screenshots/3-doctor-summary.png)
*What the doctor reads. Demo data. The sample summary is hand-written; live summaries come from Gemini.*

![The doctor's week schedule with booked, urgent and free times](docs/screenshots/4-schedule.png)
*The doctor's week: summary states, an urgent visit, free times. Demo data.*

<img src="docs/screenshots/5-book-phone-vi.png" alt="The booking page in Vietnamese on a phone, 375 pixels wide" width="300">

*Booking in Vietnamese on a phone (375 px). Demo data.*

Screenshots are taken from the app itself with `bin/rails runner script/screenshots.rb` (headless Chrome).

## Architecture

Rails 8.1 (Ruby 3.4) with Hotwire (Turbo, Stimulus), Slim views and Tailwind CSS. Sidekiq runs **inside the Puma
process**, because the free host has no free worker.

```mermaid
flowchart LR
  user([Browser]) -->|HTTPS| cf[Cloudflare]
  cf --> puma
  subgraph render [Render Free web service, Singapore]
    puma[Puma: Rails 8 + Hotwire] --- sidekiq[Sidekiq, embedded]
  end
  puma --> pg[(Neon PostgreSQL)]
  sidekiq --> pg
  puma --> redis[(Render Key Value: Redis<br/>jobs, cache, rate limits)]
  sidekiq --> redis
  sidekiq -->|the patient's own words only| gemini[Gemini API]
  sidekiq -->|HTTP API| resend[Resend: email]
  actions[GitHub Actions<br/>CI, nightly reset] --> pg
```

- **PostgreSQL (Neon)** holds everything, and enforces the important rules itself: foreign keys, check
  constraints, partial unique indexes.
- **Redis (Render Key Value)** holds Sidekiq's jobs, the cache and the rate-limit counters.
- **Gemini** writes the summary points. Specs and CI never call it: they stub our own service class.
- **Resend** sends email through its HTTP API (Render Free blocks SMTP ports).
- **Pundit** for authorization, the Rails 8 authentication generator for sign in.

## Notable decisions

Each decision has an ADR in [`docs/adr/`](docs/adr/) with its context and the options that were not chosen.

- [ADR-0001](docs/adr/0001-prevent-double-booking-with-partial-unique-index.md): a **partial unique index**
  stops double booking in the database, not only in Ruby. Booking locks the slot row, then the patient row.
- [ADR-0003](docs/adr/0003-enums-as-strings-with-check-constraints.md): enums are strings with a **check
  constraint**, readable in SQL and safe from every write path.
- [ADR-0004](docs/adr/0004-locale-in-the-url-english-and-vietnamese.md): the **locale is in the URL**, so every page
  can be shared in its language.
- [ADR-0005](docs/adr/0005-email-confirmation-without-account-enumeration.md): sign up gives the **same answer** for
  a new and an existing email, so nobody can find out who has an account.
- [ADR-0006](docs/adr/0006-sidekiq-instead-of-solid-queue.md): **Sidekiq instead of Solid Queue**, and what that
  costs: jobs outside the database transaction, jobs lost when Redis restarts, and how both are handled.
- [ADR-0007](docs/adr/0007-own-service-class-around-the-llm-library.md): **one service class** is the only code
  that calls the LLM. It takes only the patient's story, so a name or email cannot be sent.
- [ADR-0008](docs/adr/0008-free-hosting-on-render-neon-and-key-value.md): **free hosting** on Render, Neon and Key
  Value, with Sidekiq inside Puma, and the upgrade path.
- [ADR-0009](docs/adr/0009-email-through-resend-http-api.md): **email through Resend's HTTP API**, sent once per
  message even when a job runs twice.

The rules themselves (`BR-001` to `BR-073`) are in [`docs/business-rules.md`](docs/business-rules.md); specs name
the rule they test.

## Security

- **Content-Security-Policy**, enforced: scripts only from the app, with a nonce; forms only to the app.
- **Rate limits** on sign in, sign up, password reset, demo sign in and "Try again", keyed by the visitor's real IP
  behind Cloudflare (Cloudflare's ranges are trusted proxies, so a visitor cannot name their own IP). Checked on
  production with [`script/check_rate_limits.sh`](script/check_rate_limits.sh).
- **404, not 403**, for another user's data: records are loaded through Pundit scopes, so another patient's
  appointment or another doctor's visit does not exist for you.
- **Race conditions** covered by specs that run real threads: two patients booking one slot, and booking while
  the doctor closes that slot.
- **Health data stays private:** form answers and summaries are filtered from logs, signed-in pages are not cached
  (`no-store`), and only the patient's own words leave the app (to Gemini).
- No account enumeration, common passwords refused, open-redirect guard after sign in, secrets never in Git (the
  whole history is scanned with gitleaks before each release).

## Run it locally

You need Ruby 3.4.13, Docker (for PostgreSQL 17 and Redis 7) and Chrome (only for the browser specs).

```bash
# clone this repository, then:
docker compose up -d     # PostgreSQL and Redis
bin/setup                # gems, database, demo data; then starts the app
```

Open http://localhost:3000 and press **Try as a patient** or **Try as a doctor**. `bin/dev` starts Rails, the
Tailwind watcher and Sidekiq again later. Without a Gemini key, the app runs and new summaries fail with "not
configured"; the demo data already holds summaries in every state. To add a key, see
[`docs/release.md`](docs/release.md), "Credentials".

## Run the tests

```bash
bundle exec rspec        # 650+ examples: models, requests, policies, jobs, race conditions, browser specs
bin/rubocop              # lint
bin/brakeman --no-pager  # security scan
```

The browser specs (headless Chrome) are skipped when Chrome cannot start on your machine; CI runs them. CI (GitHub
Actions) runs all of the above, plus `bundler-audit` and `importmap audit`, on every pull request.

## Known limitations

- **Free tier.** The web service sleeps after 15 minutes with no visit; the first visit then waits up to a minute.
  Gemini's free tier has a quota: when it is used up, summaries fail and "Try again" works later.
- **Reset every night** at 03:17 Vietnam time: every account and booking made on the demo is deleted, and the demo
  data comes back.
- **GitHub turns off scheduled workflows** after 60 days with no activity in the repository, so the nightly reset
  stops until someone turns it on again.
- Not checked in Firefox or with a real screen reader: the Schedule page and "sign out, then Back".
- Out of scope for v1.0, listed in the PRD's "Later" section: editing a sent form, email reminders, a clinic admin
  role, and more.

## How this was built

The code was written by [Claude Code](https://claude.com/claude-code), an AI coding assistant. The owner of the
project owns the product: the PRD, the business rules and the ADRs in [`docs/`](docs/) are the owner's decisions.
The owner reviewed every pull request. Since v0.2.0, every release has been checked in the browser, in English and
Vietnamese, before it was tagged (the release notes say who checked it and when).

## Project documents

| | |
|---|---|
| [`docs/product/PRD.md`](docs/product/PRD.md) | Scope of v1.0 and the "Later" list |
| [`docs/business-rules.md`](docs/business-rules.md) | Every rule, `BR-xxx` |
| [`docs/architecture/data-model.md`](docs/architecture/data-model.md) | Tables, constraints, locks |
| [`docs/adr/`](docs/adr/) | Decisions and why |
| [`docs/design/`](docs/design/) | UI mock and design rules |
| [`docs/release.md`](docs/release.md) | Branches, versions, release steps, production checks |
| [`CONVENTION.md`](CONVENTION.md) | Rules for branches, commits, PRs, code and specs |
