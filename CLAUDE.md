# PreVisit — notes for Claude

## What this project is

PreVisit is a small clinic web app and a **portfolio project**. A patient books a 30-minute slot with a doctor and fills in a symptom form. A Sidekiq job sends the form to a free LLM and saves a short **pre-visit summary** for the doctor. The AI never diagnoses. The app uses **fake data only**.

The owner is a Rails developer who is **learning** with this project and will explain it in job interviews. Help them understand, not only finish.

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

## How to work with the owner (learning rules)

| Kind of work | Who writes it | Claude's role |
|---|---|---|
| Migrations, model setup (associations, enums, scopes, simple validations), factories | Claude | Write it, explain it line by line. The owner reviews |
| UI: views, layouts, Tailwind classes | Claude | Write it, then explain the Rails parts (forms, partials, Turbo, Stimulus, N+1 risks). The owner reviews |
| Business logic (rules, transactions, locking, policies) | Owner | Give hints, ask questions, review |
| Sidekiq jobs, Redis | Owner | Give hints, ask questions, review |
| Specs (model, request, policy, job) | Claude | Write them, then list each spec for the owner with a short explanation (compare with Minitest). The owner reads them |
| Config, CI, Docker, boilerplate | Claude | Write it, explain briefly |

- Before writing code, explain the approach in a few lines and ask the owner to choose.
- When the owner writes code, point out mistakes and ask "why" questions.
- Use **simple English**. The owner is improving their English.
- Never write a long block of business logic without being asked.
- Every PR description ends with a section **"What you need to understand"**: at most 3 key points and 1 check
  question. The owner merges a PR only after explaining those 3 points in their own words.
- At most **2 PRs per session**.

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
