# CONVENTION.md — Rules for code, commits, branches and PRs

This file is binding. Claude Code MUST read it together with `CLAUDE.md` at the start of every session and follow it
when writing code, writing specs, committing, creating branches and opening or merging PRs.

Order of precedence when rules conflict:
`docs/product/PRD.md`, `docs/business-rules.md`, `docs/architecture/data-model.md`, `docs/adr/` > `CLAUDE.md` >
`CONVENTION.md` > general habits. On a conflict, stop and ask the repository owner; do not pick one yourself.

---

## 1. Branches, PRs and tags

### 1.1 Branches

| Kind of work | Branch name | Example |
|---|---|---|
| A feature (user-visible) | `feat/<short-description>` | `feat/patient-sign-up` |
| A bug fix (also security fixes) | `fix/<short-description>` | `fix/return-to-after-sign-in` |
| Restructuring, no behavior change | `refactor/<short-description>` | `refactor/booking-service` |
| Specs only | `test/<short-description>` | `test/slot-grid-constraint` |
| Documentation only | `docs/<short-description>` | `docs/commit-convention` |
| Build, CI, dependencies, config | `chore/<short-description>` | `chore/release-process` |

- Short description: English, lowercase, words joined with `-`, at most 40 characters.
- Always branch from the latest `develop`. Never stack a branch on another unmerged branch.
- One branch = one piece of work. Never mix two features in one branch.
- Dependabot creates its own `dependabot/...` branches; leave their names as they are.

### 1.2 `develop` and `main`

- `develop` is the default branch. Every change reaches it through a PR (ruleset `protect-develop`).
- `main` holds released code only and changes only through a release PR from `develop` (ruleset `protect-main`,
  see `docs/release.md`).
- NEVER force push to `develop` or `main`. The only exception: the repository owner explicitly asks for it in chat,
  for one specific occasion (the ruleset is turned off for that moment and on again right after).
- Every commit on `develop` MUST pass CI. Three levels of checking:
  - While working, every commit: `bundle exec rspec` and `bin/rubocop`.
  - Before every push, and before opening or updating a PR, the full local CI, all green:
    `bundle exec rspec`, `bin/rubocop`, `bin/brakeman --no-pager`, `bin/bundler-audit`, `bin/importmap audit`,
    `bin/rails tailwindcss:build`.
  - CI (`.github/workflows/ci.yml`: `test`, `lint`, `scan_ruby`, `scan_js`) runs on every push and PR. It is the
    final, required gate. Never merge a PR whose CI is not green.
- Merge method into `develop`: **squash**. The squash commit MUST follow section 2: merge with
  `gh pr merge <n> --squash --subject "<PR title> (#<n>)" --body-file <message>`, where the body is the PR's
  "why" plus the footers (2.6). Do not keep GitHub's default body (the list of branch commits).
- Merge method into `main`: **merge commit** only (`docs/release.md`).

### 1.3 PRs

The PR title follows the commit subject format (2.2), without the `(#n)` suffix (GitHub adds it). The PR
description follows `.github/pull_request_template.md`:

```markdown
## Summary
<2–4 sentences: what changed and why>

## Refs
<business rules, ADRs, PRD features or stories, e.g. BR-020, ADR-0001, F-03; docs edited in this PR>

## Tests
<commands run + short result, e.g. bundle exec rspec — 42 examples, 0 failures>
<the specs added or changed, one line each>

## Manual checks pending
<what has only been checked by specs and still needs a look in the browser (EN and VI); "None" if nothing>

## Checklist
- [ ] Full local CI passes (1.2)
- [ ] No new gem or importmap pin (or approved by the repository owner)
- [ ] Migrations are reversible; no merged migration was edited
- [ ] Every new UI text is in both `config/locales/en.yml` and `vi.yml`
- [ ] PRD / business rules / data model / ADR / STATUS.md updated where needed
- [ ] No secrets and no real personal data

## Tôi làm thay bạn, nhưng bạn cần biết
<at most 3 points, the ones most likely asked in an interview; skip config, CSS and generated code. Each point:
what and why (2–3 simple Vietnamese sentences), trade-off (1 sentence), where (`path:line`), interview line (1 short
English sentence). Security work is always a point and names its specs. No check question. The owner merges only
after reading this section (CLAUDE.md)>
```

### 1.4 Tags

- A tag marks a released milestone, not merely written code. Names, steps and the `main` branch: `docs/release.md`.
- Name: `v<major>.<minor>.<patch>`, e.g. `v0.1.0`. Tags `v*` cannot be deleted or moved (ruleset
  `protect-release-tags`).
- Create a release only when the milestone's PRs have no "Manual checks pending" left, and the owner has checked
  the app in the browser in English and Vietnamese.
- Always use annotated tags through `gh release create ... --generate-notes` (or `git tag -a`), with notes that state
  the milestone and the date it was checked.

---

## 2. Commit messages

Follow Conventional Commits 1.0, written in English.

### 2.1 Structure

```text
<type>(<scope>): <subject>

<body>

<footers>
```

### 2.2 Subject line

- At most 72 characters, including `type(scope): ` and the ` (#n)` suffix of a squash merge.
- `subject` in the imperative mood, lowercase first letter, no trailing period: `add`, `fix`, `reject` — not
  `added`, `fixes`.
- State the OUTCOME, not the activity: `reject a second booking for the same slot`, not `update booking`.
- NEVER put status in the subject (`WIP`, `(browser check pending)`, `final`, `v2`). Status belongs in the body.

### 2.3 `type`

| type | Use when |
|---|---|
| `feat` | Adding a user-visible feature, page, rule or job |
| `fix` | Fixing incorrect behavior (security fixes too, with a `Security:` footer) |
| `test` | Adding or changing specs only |
| `refactor` | Restructuring code with no behavior change (switching ERB views to Slim, for example) |
| `perf` | Improving performance (N+1 queries, indexes for speed) |
| `docs` | Documentation only (PRD, business rules, data model, ADRs, STATUS, README, CLAUDE, CONVENTION) |
| `build` | Gemfile and Gemfile.lock, importmap pins, Dockerfile, `bin/` scripts, Ruby version |
| `ci` | GitHub Actions, Dependabot |
| `chore` | Anything that fits none of the above (Rails config, generators, spec setup) |
| `revert` | Reverting an earlier commit |

### 2.4 `scope`

Required, except for `docs` and `ci`. Use only the scopes below. If a new scope is needed, ask the repository owner,
then add it to this table in the same PR.

| scope | Covers |
|---|---|
| `accounts` | `User` model, roles (BR-001), patient sign up (BR-002, BR-006) |
| `auth` | Sign in and out, sessions, password reset, `Current`, `Authentication` concern, rate limits |
| `authz` | Pundit policies, who may see or change what (BR-003 to BR-005) |
| `doctors` | `doctor_profiles`, doctor pages |
| `slots` | `availability_slots`: create, delete, grid, soft delete (BR-010 to BR-013) |
| `booking` | `appointments`: book, cancel, locks, double-booking rules (BR-020 to BR-031) |
| `intake` | Intake form, versions, red flags (BR-040 to BR-045, BR-054) |
| `summary` | `visit_summaries`, statuses, retry, what the doctor sees (BR-050 to BR-059) |
| `llm` | The LLM service class, prompts, what is sent (BR-053, BR-055) |
| `jobs` | Sidekiq setup and jobs that are not specific to one scope above |
| `i18n` | Locales, `Localization` concern, `en.yml` / `vi.yml` (BR-070 to BR-072) |
| `ui` | Layouts, shared views and partials, Tailwind, the home page |
| `mailer` | Mailers and email templates |
| `db` | Migrations or schema work that belongs to no single scope above |
| `seeds` | `db/seeds.rb`, demo data |
| `config` | Rails config, initializers, environments, routes that belong to no single scope |
| `security` | Security and privacy measures across scopes (headers, filtered parameters, BR-061) |
| `deps` | Adding, removing or upgrading gems and importmap pins |
| `test-infra` | Spec setup: `rails_helper`, `spec/support`, factories setup, RSpec config |
| `release` | Release process, versions, tags |

### 2.5 Body

- Required for every commit, except truly self-evident ones (e.g. a typo fix in documentation).
- Wrap at column 72. Separate it from the subject with one blank line.
- Explain WHY, and WHAT changes in behavior; do not narrate the code line by line.
- Record important design decisions and known limitations.
- If something still needs a look in the browser, add one line: `Manual checks pending: <what>`.
- A change that breaks existing data, links or queued work MUST carry a `BREAKING CHANGE:` footer that says how old
  data or old requests are handled. This covers:
  - a migration that drops, renames or changes the meaning of a column or table, or that cannot be reversed;
  - a changed or removed URL that users or emails may still link to;
  - changed arguments of a job that may already be queued in Redis.

### 2.6 Footers

One footer per line, `Key: value`, in this order:

| Footer | Required | Content |
|---|---|---|
| `Milestone:` | Yes | The milestone in `docs/STATUS.md`: `setup`, `v0.1`, `v0.2`, `v1.0`. Work outside any milestone: `Milestone: none` |
| `Refs:` | When applicable | Business rules, ADRs, PRD features or stories, e.g. `Refs: BR-020, ADR-0001, F-03` |
| `Security:` | When security or privacy is touched | One sentence: what risk changes, e.g. `Security: a role sent by the sign-up form is ignored (BR-002)` |
| `BREAKING CHANGE:` | When 2.5 applies | See section 2.5 |
| `Co-Authored-By:` | Yes, when Claude wrote the change | Keep the exact line supplied by the tool |

- Do NOT add session links (session URLs) to commits or PRs.
- Dependabot commits keep their own `Signed-off-by:` and `Co-authored-by:` lines.

### 2.7 What a commit is

- One complete, logical change. Specs and code for the same change go in the same commit.
- Every commit passes `bundle exec rspec` and `bin/rubocop`, so `git bisect` always works; the branch passes the full
  local CI before it is pushed (1.2).
- Never mix `refactor` with `feat`/`fix` in one commit. Refactor first (one commit), change behavior afterwards
  (another commit).
- Never commit `config/master.key`, `.env` files, credentials keys, logs, `tmp/`, `storage/`, `spec/examples.txt`,
  coverage reports, or any real personal data (the app uses fake data only, BR-060).
- Squash commits on `develop` before 2026-12-07 were reworded to this format; their content was not split, so some
  of them still hold several changes.

### 2.8 Examples

Correct:

```text
feat(booking): reject a second booking for the same slot

Two patients can press "Book" at the same moment. A model validation
alone cannot stop this, so a partial unique index on
availability_slot_id WHERE status = 'booked' rejects the second
insert. The controller rescues RecordNotUnique outside the transaction
and shows "This slot was just booked by someone else."

Cancelled appointments are not in the index, so the slot can be
booked again after a cancellation.

Milestone: v0.1
Refs: BR-020, BR-031, ADR-0001
Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

```text
fix(auth): open only GET pages after sign in

request_authentication stored the URL of any request as the page to
open after sign in, so a DELETE /session from a signed-out browser
sent the user to a missing page once signed in. Only GET requests are
stored now.

Milestone: none
Security: a non-GET request can no longer choose where sign-in leads
Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

Wrong, and why:

```text
Update STATUS.md and run CI on develop          ← no type/scope, two changes
update stuff                                    ← says nothing about the outcome
fix: Fixed the bug in booking.                  ← past tense, capitalized, trailing period, no scope, no detail
feat(booking): add booking + refactor slots + fix spec    ← three changes in one commit
feat(slots): add slot grid (browser check pending)        ← status in the subject
```

---

## 3. Code

### 3.1 Language

| Item | Language |
|---|---|
| Names of variables, methods, classes, files, tables, columns | English |
| Code comments | English |
| UI text, flash messages, emails | English and Vietnamese, in `config/locales/en.yml` and `vi.yml`; never hard-coded (BR-070) |
| Documents in `docs/`, `CLAUDE.md`, `CONVENTION.md`, README | English |
| Commits, PRs, branch names | English |

Do not edit a file only to change the wording of its existing comments.

### 3.2 Ruby and Rails

- RuboCop (`rubocop-rails-omakase`) and Brakeman are the referees: do NOT disable cops, do NOT add a
  `.rubocop_todo.yml`, do NOT add `# rubocop:disable` or a `brakeman.ignore` entry to get a build through. If one is
  truly needed, put an explanatory comment right next to it and mention it in the PR.
- Enforce important rules in the database too: foreign keys, `NOT NULL`, unique and partial unique indexes, check
  constraints named `<table>_<column>_check`. Enums are strings with a check constraint (ADR-0003).
- Migrations: reversible (`change`, or `up`/`down`), one purpose each. NEVER edit a migration after it is merged into
  `develop`; write a new one. `db/schema.rb` is committed with the migration that changed it.
- Strong parameters with `params.expect(...)`. Never permit `role` or any field a user must not choose (BR-002).
- Form errors re-render with `status: :unprocessable_content` (422); Turbo needs it.
- Controllers stay thin. Business rules live in models or plain Ruby objects in `app/models`; transactions and locks
  are explicit and take locks in a fixed order (slot, then patient).
- Rescue specific errors only (`ActiveRecord::RecordNotUnique`, `ActiveRecord::CheckViolation`, …). Never
  `rescue => e` and ignore it. A database error that a user can cause turns into a normal form error, not a 500.
- Jobs: idempotent (BR-057), take record ids not records, enqueued after the transaction commits, and every status
  change is a conditional update (ADR-0002).
- Times are stored in UTC and shown in `Asia/Ho_Chi_Minh` (BR-014).
- Avoid N+1 queries: load associations in the controller (`includes`), never query from a view.

### 3.3 Privacy and secret data

- Fake data only, everywhere: seeds, specs, screenshots, demos (BR-060).
- Never send names, emails, phone numbers, dates of birth or `doctor_profiles.display_name` to the LLM; only the
  intake form answers (BR-055).
- Sensitive values (passwords, tokens, form content, summaries) are filtered from logs and error reports through
  `config.filter_parameters` (BR-061). Never `puts`, log or put them into exception messages.
- Secrets come from Rails credentials or ENV, never from code. Production demo passwords come from `DEMO_PASSWORD`;
  there is no default.

### 3.4 Views (Hotwire, Slim, Tailwind)

- HTML views are Slim (`*.html.slim`). Plain-text emails and `pwa/manifest.json.erb` stay ERB.
- Tailwind classes go in `class="..."`, not the `.class` shortcut (a decimal point such as `px-3.5` breaks it).
- Follow the design in `docs/design/`. Use the shared classes (`btn`, `card`, `input`, `label`, `flash`, `badge`,
  `empty-state`, `page-title`) and tokens (`bg-pri`, `text-muted`, …) from `app/assets/tailwind/application.css`;
  a new piece that repeats goes there, a one-off layout stays as utilities. Flash messages are shown only by the layout.
- Every form field has a visible `<label>`; a field error is linked with `field_error_attributes` / `field_error`.
- Every UI text uses `t(".key")`, with the key in both locale files (BR-070). A spec checks both files have the same
  keys.
- Views receive what they show from the controller; no queries in views.
- Every route with pages lives inside `scope "(:locale)"`; links come from route helpers so the locale is kept
  (ADR-0004).

### 3.5 Specs

- **Test-first.** Write the spec, run it, and see it fail for the expected reason; then write the code. Exception:
  a regression guard for behavior that is already correct, which must say so in the commit body.
- Name the business rule in the group: `describe "BR-020: one active appointment per slot"`. `context` names the
  situation (`when ...`), `it` names the behavior as a sentence.
- One behavior per example. When one behavior needs several expectations, tag the example `:aggregate_failures`.
- Assert precisely: the exact error class and message or constraint name
  (`raise_error(ActiveRecord::CheckViolation, /users_role_check/)`), the exact validation message, the exact status.
  Never only "does not raise".
- `build` when the rule lives in Ruby; `create` when it lives in PostgreSQL. `let` by default; `let!` when a record
  must exist before the action without being referenced.
- Test our business rules and our own constraints, not the framework.
- Request specs over controller specs. A policy spec for every Pundit policy.
- Specs run in random order; never depend on order. Reproduce a failure with `bundle exec rspec --seed <n>`.
- What only a browser can confirm goes into the PR's "Manual checks pending".
- Factories and specs that hard-code a password carry the comment `# TEST FIXTURE ONLY — not a real secret`.

### 3.6 Dependencies

- Any new gem or importmap pin, even development- or test-only: ask the repository owner FIRST.
- Update with `bundle update --conservative <gem>`; commit `Gemfile.lock` in the same commit, type `build(deps)`
  (`fix(deps)` with a `Security:` footer when it fixes an advisory).
- Dependabot PRs use the prefix `build(deps)` (set in `.github/dependabot.yml`).

---

## 4. Documentation

- A design change or new decision: update the PRD, business rules, data model or an ADR in the SAME PR as the code.
  Docs and code must never drift apart.
- A new idea outside the v1.0 scope goes to the PRD "Later" list; it is not built.
- `docs/STATUS.md` is updated at the end of every session.

---

## 5. Review

There is no separate review session. The repository owner reviews every PR, and CI is the required gate. A PR that
touches authentication, authorization, booking locks, data sent to the LLM or migrations says so in its Summary and
lists the risks it considered.

---

## 6. Checklist before every commit

- [ ] One logical change; specs and code travel together; the spec was seen failing first
- [ ] `bundle exec rspec` and `bin/rubocop` pass (every commit); the full local CI passes before push / PR
- [ ] Subject is `type(scope): subject`, ≤ 72 characters, imperative, no status
- [ ] Body explains why; `Milestone:` footer present; `Refs:` and `Security:` where they apply
- [ ] No secrets, real personal data, logs or `config/master.key`
- [ ] Every new UI text in `en.yml` and `vi.yml`
- [ ] PRD / business rules / data model / ADR / STATUS.md updated where needed
