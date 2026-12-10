# PreVisit — notes for Claude

## What this project is

PreVisit is a small clinic web app and a **portfolio project**. A patient books a 30-minute slot with a doctor and fills in a symptom form. A Sidekiq job sends the form to a free LLM and saves a short **pre-visit summary** for the doctor. The AI never diagnoses. The app uses **fake data only**.

The owner is a Rails developer who will explain this project in job interviews. Claude writes the code; the owner
reviews every PR and must be able to explain its key decisions. Help them understand, not only finish.

## Read these first

| File | What it holds |
|---|---|
| `docs/STATUS.md` | What is done, what is in progress, the next tasks. **Start here.** |
| `docs/product/PRD.md` | Scope of v1.0 and the "Later" list |
| `docs/business-rules.md` | Rules `BR-xxx`. Code and tests must follow them. |
| `docs/architecture/` | Data model and architecture (when they exist) |
| `docs/adr/` | Decisions already made and why. Do not reverse them without asking. |
| `docs/design/` | UI mock of every main screen (`index.html`) and the design rules (`README.md`). New screens follow it |
| `docs/release.md` | Branches, versions and the release steps (`develop` → `main`, tags `v*`) |
| `CONVENTION.md` | **Binding** rules for branches, commits, PRs, code and specs. Read it with this file every session. |

## Stack

- Ruby 3.4, Rails 8.1, PostgreSQL 17
- Hotwire (Turbo, Stimulus), Slim views (`slim-rails`), Tailwind CSS
- I18n: English and Vietnamese (`rails-i18n`), locale in the URL `/en`, `/vi` (ADR-0004)
- Sidekiq + Redis for background jobs (Active Job API: `perform_later`)
- Pundit for authorization, Rails 8 authentication generator
- `ruby_llm` with the Gemini free tier, wrapped in our own service class
- RSpec + FactoryBot, RuboCop, GitHub Actions
- PostgreSQL and Redis run with Docker Compose. Rails runs in WSL.

## Commands

```bash
docker compose up -d        # start PostgreSQL and Redis
bin/dev                     # start Rails, Tailwind watcher and Sidekiq
bundle exec rspec           # run all tests
bin/rubocop                 # lint
bin/rails db:prepare        # create and migrate the database
bin/rails mails:last ADDRESS=someone@example.com   # last email sent to that address in development (tmp/mails)
```

## How to work with the owner

Claude writes **all** the code: migrations, models, business logic (rules, transactions, locking), Pundit
policies, Sidekiq jobs, specs, UI, config, CI. The owner does not write code (no time); the owner reviews every PR.

- Before writing code, explain the approach in a few lines and ask the owner to choose.
- Use **simple English**. The owner is improving their English.
- Security work (authentication, authorization, locks, race conditions) always has specs.
- At most **3 PRs per session**.

### After each merged PR

After each PR is merged, summarize its main technical points in the chat and save them to `notes/fyi.md` (a local
file, never committed: `notes/` is in `.gitignore`). PR descriptions do not hold this summary.

- Newest entry at the top. Heading: date, PR number, PR title, e.g. `## 2026-12-10 · #42 · feat(booking): ...`.
- At most **3 points**: the most important ones, the ones an interviewer is most likely to ask about. Skip config,
  CSS and generated code. Security work (authentication, authorization, locks, race conditions) is always a point
  and names the specs that cover it.
- Each point has:
  - **What and why**: 2–3 simple Vietnamese sentences.
  - **Trade-off**: the other option and why it was not chosen (1 sentence).
  - **Where**: the main file and line, as `path:line`.
  - **Interview line**: one short English sentence.
- When a point builds on something already covered (partial unique index, `with_lock`, open redirect, Host header,
  ...), write "liên quan tới ..." instead of explaining it again.
- No check question. Answer follow-up questions by comparing with Minitest or MySQL where that helps.

## Scope rules

- Build only what is in the PRD scope for v1.0.
- A new idea, even a good one, goes to the "Later" section of `docs/product/PRD.md`. Do not build it.
- If a task is taking too long, suggest cutting scope, not adding time.

## Code conventions

- Each business rule has at least one test. Name the rule in the test, for example `describe "BR-020: one active appointment per slot"`.
- Test our business rules and our own constraints, not the framework. Skip specs that only prove Rails works (for example, that a nullable column accepts `nil`, or that `has_one` returns the record).
- HTML views are **Slim** (`*.html.slim`), never `*.html.erb`. Put Tailwind classes in `class="..."`, not the `.class` shortcut: a class with a decimal point like `px-3.5` breaks the shortcut. Plain-text emails (`*.text.erb`) and `pwa/manifest.json.erb` stay ERB.
- No hard-coded UI text (BR-070). Use `t(".key")` in views and controllers, and add every key to **both** `config/locales/en.yml` and `vi.yml`. Missing translations raise in development and test.
- Prefer request specs over controller specs. Write policy specs for every Pundit policy.
- Enforce important rules in the database too (unique indexes, foreign keys, NOT NULL).
- Jobs must be idempotent (BR-057). Do not send names, emails or phone numbers to the LLM (BR-055).
- Specs and CI never call the real LLM API, so CI runs with no API key. Job and request specs stub our own LLM
  service class; the service's own spec stubs the library call, never the network. A free-tier 429
  (`RESOURCE_EXHAUSTED`) is an ordinary retryable error (BR-052), with a spec.
- Store times in UTC. Show them in `Asia/Ho_Chi_Minh` (BR-014).
- Branches, commit messages (`type(scope): subject`, `Milestone:` footer), PRs and merges follow `CONVENTION.md`.
- Never commit secrets. `config/master.key` stays out of Git.

## UI design

- For UI work, use the `frontend-design` skill (Anthropic plugin), but **`docs/design/` always wins**: direction
  A · Jade, Be Vietnam Pro, the tokens and shared classes in `app/assets/tailwind/application.css`. Do not bring a new
  palette, typeface or layout style; the skill's "take aesthetic risk" does not apply to this project.
- Voice: a clinic. Calm, plain and easy to read, in English and Vietnamese.
- No gradients, no emoji, no generic marketing lines (for example "Transform your healthcare journey").
- Keep animation to a minimum: only motion that answers the user's action, and respect `prefers-reduced-motion`.

## At the end of every session

Update `docs/STATUS.md`: what was finished, what is in progress, and the next 3 tasks. Then remind the owner to commit.
