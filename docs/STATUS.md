# PreVisit — Status

**Last updated:** 2026-12-14

## Done

- PRD v0.1 (`docs/product/PRD.md`)
- Business rules v0.2, all default values confirmed (`docs/business-rules.md`)
- `rails new previsit --database=postgresql --css=tailwind --skip-test` (Ruby 3.4.11, Rails 8.1.4)
- Repository pushed to GitHub
- `CLAUDE.md` and this status file
- Development setup (PR #5, merged 2026-11-17):
  - PostgreSQL service inside WSL stopped (avoids a port 5432 conflict)
  - Docker Compose for PostgreSQL 17 and Redis 7 (`compose.yml`)
  - `config/database.yml` points to the Docker database
  - RSpec + FactoryBot
  - Sidekiq as the Active Job adapter, Solid Queue removed
  - GitHub Actions runs RSpec with PostgreSQL and Redis
- Ruby 3.4.13 and Brakeman 8.1.1 (PR #10), bootsnap 1.26.2 (PR #7), puma 8.1.4 (PR #13)
- Security fix (PR #16): `image_processing` removed (not used), `rack` 3.2.9, `websocket-driver` 0.9.2
- Data model and business rules v0.3 (PR #9). All v1.0 tables are designed, no open questions:
  - A doctor is a `users` row with `role = 'doctor'`, plus `doctor_profiles` (1-to-1)
  - `availability_slots`: `starts_at` on a 30-minute grid (check constraint), soft delete with `deleted_at`,
    partial unique index on `[doctor_id, starts_at] WHERE deleted_at IS NULL` (BR-012, BR-013)
  - BR-022 and BR-023 are checked in Ruby with `patient.lock!`. Booking and slot deletion lock the slot row first
  - `symptom_start` is a fixed list (BR-041). Every summary status change is a conditional update
- ADRs:
  - ADR-0001 partial unique index against double booking (PR #11)
  - ADR-0002 editable intake form with one summary per version (PR #14)
  - ADR-0003 enums as strings with check constraints (PR #15)
- HTML views in Slim instead of ERB, `slim-rails` (PR #18)
- Generators make only model and request specs; new work split in `CLAUDE.md` (PR #20)
- Rails 8 authentication, `users.role` (patient/doctor, `users_role_check`), home page with sign in/out, first model specs (PR #19)
- Active Storage variant processing disabled, no more `image_processing` boot warning (PR #21)
- `doctor_profiles` with `display_name`, demo seeds (production only with `SEED_DEMO=1` and `DEMO_PASSWORD`),
  DoctorProfile specs, RSpec in random order (PR #22)
- English and Vietnamese UI, locale in the URL `/en`, `/vi` (PR #23, ADR-0004, BR-070 to BR-072)
- Patient sign up (PR #24, US-01, BR-002, BR-006): always a patient, EN and VI
- Release process (`docs/release.md`); GitHub rulesets `protect-main` and `protect-release-tags`; CI spec that
  `en.yml` and `vi.yml` have the same keys
- `CONVENTION.md`: binding rules for branches, commits, PRs, code and specs; PR template; Dependabot prefixes (PR #26).
  The 24 earlier commits on `develop` were reworded to the convention, and all authors set to Samuel Cruz
- Sidekiq web dashboard unmounted until v0.2 (PR #28); sidekiq 8.1.8 (PR #27)
- Development emails written to `tmp/mails`, read with `bin/rails mails:last ADDRESS=...` (PR #30)
- Email confirmation and sign up that does not reveal existing accounts (PR #29, BR-002, BR-006 to BR-008, BR-072,
  ADR-0005): same response for new and existing emails, confirm page with a button, unconfirmed accounts cannot sign
  in, every email in Vietnamese then English. Checked in the browser on 2026-12-07, all items passed
- UI redesign, steps 1 and 2 (PR #32 mock, direction A · Jade; PR #33 UI foundation): Tailwind `@theme` tokens,
  shared components, self-hosted Be Vietnam Pro, layout with a phone menu, accessible field errors, all existing
  pages restyled (`docs/design/README.md`)
- Owner's review of the restyled pages (PR #34): password hint, natural EN and VI text with voice and terms rules,
  one sentence per field error, doctor name in the header
- Owner's browser review (PR #35): field errors show the message only, static 404/422/500 pages in VI and EN,
  "Dr." / "BS." title from the locale (`display_name` has no title), wrong sign-in keeps the email, flash in the
  form column, doctor note on the home page

- **v0.1 released on 2026-12-10 as `v0.1.0`** (target 2026-12-06: 4 days late). Release PR #46 (merge commit
  `2447c6f` on `main`), tag and GitHub release `v0.1.0`. `main` was created that day from the first commit
  (`ffe5ab4`), so the release PR held the whole milestone (`docs/release.md`). How v0.1 went:
  - Done: authentication, `users.role`, home page (PR #19), doctor profiles and demo seeds (PR #22).
  - Done: English and Vietnamese UI (PR #23), patient sign up (PR #24), email confirmation (PR #29).
  - Done: UI redesign steps 1 and 2 (PR #32, #33), reviews (PR #34, #35). Step 3: new screens follow
    `docs/design/index.html`.
  - Done: slot foundation (PR #36): Pundit set up, `availability_slots` table (grid check, partial unique index)
    with database specs, `AvailabilitySlotPolicy` (`create?`, `destroy?`, `Scope`) with policy specs.
  - Done: `config.time_zone = "Asia/Ho_Chi_Minh"` with a BR-014 spec (PR #37; it was UTC before).
  - Done: availability slots, part 2 (PR #38, merged 2026-12-08 at the owner's request **before** the owner
    explained its 3 "What you need to understand" points). Written by Claude at the owner's request: slot validations (BR-010 grid, BR-011 window and "must be
    a doctor", one error per field), `save_unless_overlapping` (BR-012), `soft_delete!` with `with_lock` (BR-013),
    EN/VI error texts, 14 model specs. The Schedule page (`/schedule`, owner's choices 2026-12-08): week grid with
    rows only for times that have a slot, stacked day list on a phone, a form with all 48 start times, delete with
    a confirm; `ScheduleWeek` groups the week's slots (one query); policy `index?`; "Schedule" link for doctors in
    the header and on the home page; 22 request and policy specs.
    Fixed after the owner's browser checks (2026-12-08, all re-checked): the form starts at tomorrow 09:00; new VI
    hint; `aria-current` on the Schedule link; the delete button fits a narrow grid cell (container query; checked
    at 375/768/1024/1280px); a forbidden request goes to the home page, not "back" (no redirect loop), in the URL's
    language (`rescue_from` runs outside the locale's `around_action`). 136 examples.
    Decisions (2026-12-07): BR-011 "future" = after `Time.current`; "30 days" = until the end of the 30th day in
    `Asia/Ho_Chi_Minh`; a Ruby grid validation for a clear message (the check constraint stays); overlap = rescue
    `RecordNotUnique` only, no uniqueness validation (ADR-0001); delete = `slot.lock!` + soft delete in a model
    method, a deleted slot gives 404. **The "no active appointment" check of BR-013 and its race spec come with the
    booking PR**, because `appointments` does not exist yet. This PR does only `lock!` + soft delete.
  - Done: `CLAUDE.md` "UI design" rules (the `frontend-design` skill, but `docs/design/` wins) and the PRD F-08
    plan for search engines and sharing (PR #39).
  - Done: Schedule page UX (PR #40, merged 2026-12-08 at the owner's request before the owner explained its
    points): a doctor lands on Schedule after sign in (the page that asked for sign in wins, but only a page on this host: open redirect guard); today is
    tinted with `aria-current="date"`; after adding a slot the form keeps the day and moves to the next half hour;
    a "This week" link on other weeks.
  - Done: the owner explained the "What you need to understand" points of PR #38, #39 and #40 in their own words
    and answered the check questions (2026-12-08, reviewed by Claude). All points correct. Notes from the review:
    - #38: race conditions are the reason only for rules across rows (overlap); a check constraint on one row
      (the grid) is there to stop every write path, not races. `with_lock` reloads, so the second request sees
      the first one's `deleted_at`.
    - #39: `noindex` is not a security control; authentication protects private pages. The allowlist matters
      for public pages with a token (password reset, email confirmation).
    - #40: the classic open redirect (a `return_to` query param) does not exist here; the return URL is written
      by the app into the signed session, so `internal_path` is defense in depth. Check question part 1 was
      answered wrong: with the host check kept, returning the whole URL fails no spec (mutation test: 0
      failures); only removing both layers fails spec line 98 with `OpenRedirectError`. Lesson: when guessing
      which spec fails, walk the code line by line.
  - Done: booking PR 1, foundation (PR #42, merged 2026-12-10): `appointments` table (partial unique index `index_appointments_on_slot_when_booked`, ADR-0001;
    `appointments_status_check`; `appointments_cancelled_at_check`), `Appointment` model with the ADR-0001
    uniqueness validation for a clear message, factory, database specs; BR-013: `soft_delete!` raises
    `AvailabilitySlot::HasBooking` for a booked slot, and the Schedule page shows why. The BR-013 race spec moved
    to PR 2 (owner's choice), so it uses the real booking code.
  - Done: new way of working (PR #43, 2026-12-10, owner's decision). Claude writes all code, business logic and
    jobs included; at most 3 PRs per session. PR descriptions have no learning section any more: after each merged
    PR Claude sums up its main points in the chat and in `notes/fyi.md` (local, in `.gitignore`). The notes for
    every merged PR worth learning from (#5 to #43) were written on 2026-12-10, with a topic index.
  - Done: booking PR 2, book a slot (PR #44, merged 2026-12-10; owner's choices: a model
    method, plain GET links, race specs with real threads). `Appointment.book(slot:, patient:)` locks the slot,
    then the patient, and refuses BR-013, BR-021, BR-023, BR-022 with one reason; BR-020 by the validation and the
    index (`RecordNotUnique` rescued outside the transaction). `spec/models/booking_race_spec.rb` runs delete and
    booking (both orders) and two patients on one slot in two threads with two connections (transactional tests
    off for that file); mutation-tested. The booking page `/book` (doctor, day, time, confirm) loads in a fixed
    number of queries (N+1 spec); `AppointmentPolicy` (patients only); `AvailabilitySlotPolicy::BookableScope`
    for the free slots, separate from `Scope` so the Schedule page still answers 404 to patients. "Book a visit"
    in the header and on the home page. A booking lands on the home page until "My appointments" exists (PR 3).
    The owner checked it in the browser on 2026-12-10, all correct: BR-013, BR-020 to BR-023, POST with CSRF, the
    server checks again, a doctor cannot book, an unknown slot is a 404. Fixed after that review: "Còn 3 khung
    giờ" / "3 times left" and "Không còn giờ trống"; `doctor_profiles.specialty` is a code with
    `doctor_profiles_specialty_check`, named through `en.yml` / `vi.yml` (booking page and home sample card);
    a long doctor name wraps on a phone.
  - Done: booking PR 3, "My appointments" and cancel (PR #45, merged 2026-12-10; owner's choices
    2026-12-10: lock only the appointment row to cancel; past and cancelled appointments folded below).
    `Appointment#cancel!` under `with_lock` (a double click keeps the first `cancelled_at`), refuses BR-030 with
    `Appointment::TooLateToCancel`; the row stays (BR-024) and the slot is free again (BR-031). `/appointments`:
    upcoming first with Cancel or the BR-030 text, then a closed "Past and cancelled" list; no N+1 (spec).
    `AppointmentPolicy` `index?`, `cancel?` (own only) and `Scope` (a patient's own; none for doctors until F-06),
    so another patient's appointment is a 404. A booking lands on "My appointments"; "My appointments" in the
    header. The Schedule page shows "Booked" / "Đã đặt" with no delete button (preloaded `booked_appointment`,
    no N+1). `data-model.md` has "Cancel an appointment".
    The owner checked it in the browser on 2026-12-10, all correct: the list, cancel, BR-030 (page and server),
    BR-031, "Past and cancelled", "Booked" on the Schedule page, IDOR → 404, doctors kept out of /appointments.
    Fixed after that review: the Cancel button's aria-label has the date and time; a second cancel raises
    `Appointment::AlreadyCancelled` and says "This appointment was already cancelled." instead of a second
    success (spec); on a phone the date block stays left of the text.

- **v0.2 released on 2026-12-11 as `v0.2.0`** (target 2026-12-13: 2 days early). Release PR #59 (merge commit
  `62c40ab` on `main`), annotated tag `v0.2.0` (tag object `3f2e0ea`), GitHub release "v0.2.0: Intake form and AI
  pre-visit summary", published 2026-12-11 06:52 UTC. Checked in the browser by the advisor on the owner's behalf,
  in English and Vietnamese, on 2026-12-11 (`develop` against business rules v0.12). Known limitations in the
  release notes: the Schedule page and "sign out, then Back" not checked in Firefox or with a real screen reader;
  the Gemini free tier. How v0.2 went (plan of 2026-12-10: 3 working days, 11 to 13 December, one PR per day):

  | Day | PR | Content | Rules |
  |---|---|---|---|
  | 11 Dec | v0.2 PR 1, intake form | `intake_forms` table and model (with `locale`, BR-073), the form page from "My appointments" (fields of BR-041), sent once, "late" mark (BR-042), the 10-minute cutoff and no sending when cancelled (BR-043, BR-045), red flags by a keyword rule with the 115 message (BR-054), the "demo, no real health information" notice (BR-062) | BR-040 to BR-045, BR-054, BR-062, BR-073 |
  | 12 Dec | v0.2 PR 2, AI summary | `visit_summaries` table, one summary per form by a unique index (BR-057), created `pending` in the form's transaction and the job enqueued after commit (BR-050), our own LLM service class around `ruby_llm` + Gemini **free tier**, only the form content and its locale sent (BR-055, BR-073), restate-only prompt (BR-053), 3 retries then `failed`, a 429 `RESOURCE_EXHAUSTED` on the same path (BR-052); specs stub the service class, CI needs no key | BR-050 to BR-057, BR-073 |
  | 13 Dec | v0.2 PR 3, the doctor's appointment page | From a "Booked" slot on the Schedule page: the patient (email for now), the form, the summary with its status and the "AI-generated" label (BR-056), "Retry" on a failed summary (BR-052), the urgent mark (BR-054); only the doctor of the appointment (BR-004, BR-005; another doctor's is a 404); summary status on the Schedule page (US-11) | BR-004, BR-005, BR-051, BR-052, BR-056 |

  **Scope cut, approved by the owner on 2026-12-10:** the form is sent **once** and cannot be edited. One form, one
  summary. Versions (BR-044), `skipped` (BR-058) and "stale" (BR-059) are in the PRD "Later" list; ADR-0002 is
  "Deferred", with what still applies and how to bring it back. Business rules v0.6.

  **Summary language, decided by the owner on 2026-12-10 (BR-073):** the language the patient used to send the
  form. `intake_forms.locale` (`en`/`vi`, NOT NULL, `intake_forms_locale_check`) comes from the request's locale;
  the job puts it in the prompt. The "AI-generated" label, the status and "Retry" follow the doctor's UI language;
  only the summary text follows the form.
  Also out of v0.2: the Sidekiq web dashboard (stays unmounted, "Later"), ADR-0006 and ADR-0007 (short, written
  with PR 2 only if time allows).

  **PR 2, AI summary: merged on 2026-12-10 (PR #49)** ( owner's decisions: `ruby_llm
  ~> 2.2`, at most 4 calls with the gem's retries off, `request_timeout` 30, `error_code` with a check constraint,
  the model in a setting). `visit_summaries` (one per form, a check constraint per state); the pending summary in
  the form's transaction and the job enqueued after the commit (`enqueue_after_transaction_commit`, with a
  rollback spec); `VisitSummaryWriter` (ADR-0007): only answers and locale, restate-only prompt with the patient's
  text read as data, temperature 0.2, a 600-token cap, thinking off, errors turned into Retryable / Permanent with
  codes, empty or filtered answers fail with `empty_response`, logs at `warn` with redacted error messages
  (BR-061); `SummarizeIntakeFormJob`: idempotent, conditional updates with `updated_at` set by hand, `retry_on`
  4 attempts `:polynomially_longer`, `rescue_from StandardError` first (handler order), Sidekiq retries off;
  `VisitSummary#retry!` for a failed summary or one pending more than 10 minutes (BR-052, business rules v0.8).
  The owner's real-key test (2026-12-10) found and fixed three problems in this PR: SQL logs inlined values
  (Query Log Tags off in development), `with_thinking(false)` raised `ArgumentError` for this model (now effort
  `:minimal`, a 1500-token cap, and unexpected errors logged), and the summary's `content` was not filtered (now
  `/\Acontent\z/`, with a spec listing every health column). Both test summaries (EN, VI) came back `ready`, in
  the form's language, restating only. Keys live in development credentials, never in Git, even encrypted
  (`docs/release.md`, "Credentials").

  **UI/UX polish before v0.2.0 (owner's and advisor's walkthrough, 2026-12-10)**, in three PRs: A, the demo is
  ready (free times for every doctor, patient1 with room to book, one-click demo sign in behind `DEMO_LOGIN`); B,
  UX (patients land on My appointments, the doctor's page puts the date first and the summary before the answers,
  visible states and "Urgent" on the Schedule grid, the form deadline and a quieter Cancel); C, a more useful
  summary (a free-text "in your own words" field, a one-line digest plus 2-4 points). Grown the same day, with the
  advisor's answers, to five PRs, all required in v0.2.0 on 13 December, at most 3 PRs per session.

  **Rules until `v0.2.0` (owner, 2026-12-10, confirmed 2026-12-11).** These replace "when late, cut scope, not
  time" above for v0.2: **no scope cut and no date change**, `v0.2.0` ships on 13 December with A to E. At most 3 PRs
  per session. A PR is squash merged into `develop` when CI is green **and** the advisor has checked it in the
  browser; its FYI is written after the merge (chat + `notes/fyi.md`) and the owner reads it later.
  **Order changed by the owner on 2026-12-11: #53 (B) → C → D → E** (was C → E → D). With no cut and no delay, the
  riskiest work goes first: D depends on the Gemini free tier and on the owner's real-key test of two summaries,
  while E depends on nothing outside the app. 11 December: #53, C and D (the 3 PRs of this session); 12 December:
  E; 13 December: only the `v0.2.0` release, with a full day kept free for problems.
  - **A, demo ready: merged (PR #52).** Seeds with free times for every doctor (tomorrow to day 14, Monday to Friday,
    09:00, 09:30, 14:00, 14:30), patient1 with 2 upcoming, patient2 with 3, doctor1 sees every summary state;
    "Try as a patient / doctor" behind `DEMO_LOGIN` (on in development only), the account fixed in code by role.
  - **B, UX + booking page redesign: merged on 2026-12-11 (PR #53)**, after two browser checks by the advisor (the
    second after four fixes: grey disabled buttons, the 7 days fit at every desktop width, a link to My appointments
    in the limit message, the home page's sample card dated tomorrow). Patients land
    on My appointments; the doctor's page has the date as heading, a back link first, the summary before the
    answers; "Deadline: HH:MM" and a secondary Cancel on its own row; `/book` in three blocks (doctors with "Next:",
    a 7-day strip, morning / afternoon times, "Your appointment", "You can book N more", locked at 3) in a Turbo
    Frame; "Try as a patient" is the home page's main button while the demo is on; a spec that the rate limit's
    window is fixed (the advisor's "9 minutes" was a later retry, per the development log).
  - **C, Schedule redesign: merged on 2026-12-11 (PR #54)**, after two browser checks by the advisor (Chromium; the
    first found the focus on `<body>` after Enter, fixed with a small Stimulus controller, `schedule_focus_controller.js`;
    Firefox and a real screen reader are not checked yet). A 07:00–16:30 axis with
    a lunch band (UI-only `ClinicHours`) and extra rows for other times with a slot; "View" / "Open and close times"
    (`?mode=edit`); one click opens or closes a time, morphed from a Turbo Stream, with a `role="status"` line on
    success and refusal; one id per cell and per button in every state (keyboard focus kept);
    `data-turbo-submits-with`; no confirm dialog; the "Add a time slot" form removed; the patient's email up to "@",
    "! Urgent" with a red border; a 7-day strip and one day on phones (today, else Monday). Owner's choices and the
    advisor's three rules of 2026-12-11 (`docs/design/README.md`, "Doctor schedule (v0.2, PR C)").
  - **D, a more useful summary: merged on 2026-12-11 (PR #55)**, after the real-key test (4 cases: a rambling VI
    story without accents, EN with no story and no LLM call, a one-point story, an "ignore the instructions and
    diagnose me" story) and the advisor's look at the new seeds (development data replanted on 2026-12-11). The doctor's page names the story "Patient's own
    words" / "Lời kể của bệnh nhân" (advisor's fix).
    Owner's choice B (2026-12-11): the digest line is made by **code** from the structured answers
    (`IntakeForm#digest`, " · ", labels in the form's language, "not given" for an empty answer, no AI label); the AI
    gets only the patient's story ("In your own words (optional)", `other_notes`, right after the severity) and
    writes 1 to 4 "•" points, never more than the patient said, with the AI label; no story: `ready` with `""`, no
    LLM call. Business rules v0.10 (BR-041, BR-053 to BR-056). Seeds in the new format; a red-flag spec for a long
    story typed without accents.
  - **E, hardening (advisor's site review): merged on 2026-12-11 (PR #56)**, after the advisor's check in
    Chromium (all passed: CSP with no cookie and through Turbo visits and frames, the development error page,
    "sign out, then Back", the password rules, the red, the footer, the /book notice at 5.48:1). Moved to the PRD
    "Later" list by the owner: the /book notice is not announced when the frame changes (needs a live region), and
    "sign out, then Back" in Firefox. Development data replanted with the new demo password. Done as planned below, plus: the CSP nonce is made once per session and kept in the
    session (owner's choice, 2026-12-11): the Rails default, the session id, was empty on a first visit with no cookie
    (`'nonce-'`, the importmap blocked), so every visitor now gets the session cookie on the first page (new BR-063,
    an essential cookie); a failed password reset now says why (it always said "don't match"); BR-030's sentence
    gives the phone, "Please call the clinic: 028 0000 0000."; business rules v0.11. Manual checks for the advisor:
    a private window on `/vi` with no CSP error in the console and the progress bar on 2–3 Turbo visits; a form, sign
    out, Back in Chrome and Firefox; the new red next to the jade. Development keeps the old demo password until
    `bin/rails db:seed:replant` (ask first: it deletes the development data).
    The plan: about 20 common passwords and all-space passwords refused (demo
    password `previsit-demo-2026`), one alert red `#B42318` (5.59:1) for text, dots and borders everywhere, the
    clinic contact in the footer, exactly "[DEMO] Phòng khám PreVisit · 028 0000 0000 · 1 Đường Mẫu, Phường Sài
    Gòn, TP. Hồ Chí Minh" (no "Quận": districts were abolished on 1 July 2025), and as a `tel:` link in BR-030's
    sentence; `no-store` and Turbo `no-cache` on every signed-in page, no cache-clearing JavaScript if the manual
    "sign out, then Back" check passes in Chrome and Firefox; an enforced Content-Security-Policy (not report-only)
    with `form-action 'self'`, loosened for development only if the web-console error page breaks; the advisor's
    "Later" list into the PRD. **Added 2026-12-11 (advisor's finding, owner's option A):** booking needs 1 hour
    (BR-021) but cancelling online needs 2 (BR-030), so a time 1–2 hours away can never be cancelled online, and the
    patient is not told. On `/book`, "Your appointment" says so before Confirm when the chosen time is less than 2
    hours away ("This visit is less than 2 hours away, so it cannot be cancelled online.", EN and VI, from
    `Appointment::CANCEL_NOTICE`), with a spec; BR-030 in `docs/business-rules.md` says it too. Its own commit in
    PR E, no new PR.

  **PR 3, the doctor's appointment page: merged on 2026-12-10 (PR #50)** (branch `feat/doctor-appointment-page`,
  owner's plan and answers of 2026-12-10). `/schedule/appointments/:id` in `DoctorAppointmentsController`, loaded
  through a separate `AppointmentPolicy::DoctorScope` (another doctor's appointment and any appointment for a
  patient are a 404; `Scope` untouched, so the patient's pages stay 404 for doctors). The page: patient email,
  "Cancelled" and "Late" badges, red flags first, the answers (a partial shared with the patient's form page), and
  the summary: ready as escaped plain text with `lang` and the new BR-056 label (business rules v0.9), failed with
  a message per error code, pending with "Check again". Try again calls `retry!` only, refuses a cancelled
  appointment, gives a 404 with no form or summary, is limited to 5 in 10 minutes per doctor; tests now use a
  memory cache cleared before every example (84 specs fail without the clear). The Schedule page links booked
  slots, past ones too, and shows US-11 states (words in the phone list, an aria-label and a red dot in the
  grid), with forms and summaries preloaded. Seeds add five demo appointments in every summary state, with no job.

  **PR 1, intake form: merged on 2026-12-10 (PR #48)**, after the owner's browser check and four fixes (red flags matched by whole words with their accents, the length message, `aria-invalid="true"`, "Form deadline passed"). `intake_forms` (answers in
  jsonb with the BR-041 checks, `locale`, `red_flags` codes with a check constraint); `IntakeForm.submit` under the
  appointment lock (the same lock as `cancel!`, so no form for an appointment cancelled a moment ago), sent once,
  10-minute cutoff, a second send stopped by the unique index; red flags by English and Vietnamese keywords,
  compared without accents; the form page with the BR-062 demo notice, the late notice and the 115 alert; "Form
  needed / sent / not sent" on "My appointments"; BR-061 log filtering added (it was missing). BR-041 now caps
  current medicines and allergies at 500 characters (they go to the LLM).

- `allow_browser versions: :modern` removed (2026-12-12, owner's request after a 406 in Messenger on iOS): it blocks
  every browser below Safari 17.2 / Chrome 120, so any phone on iOS 17.1 or older, or an Android WebView below
  Chrome 120, got "Your browser is not supported", in-app browsers (Messenger, Zalo, LinkedIn, ...) and plain Safari
  alike. In-app browsers report the iOS version (iOS) or the WebView's Chrome version (Android). The app needs no
  feature the block protected (plain HTML forms); an old browser gets a plainer page instead (Tailwind 4 targets
  Safari 16.4+, Chrome 111+). `spec/requests/browsers_spec.rb`: 17 User-Agents, 7 of them refused before.
- **v1.0 released on 2026-12-13 as `v1.0.0`** (target 2026-12-15: 2 days early). Release PR #79 (merge commit
  `57ba7f6` on `main`), annotated tag `v1.0.0` (tag object `f23d0f0`), GitHub release "v1.0.0: Live on
  previsit.io.vn with a one-click demo", published 2026-12-13 04:04 UTC. Render and the nightly reset deploy from
  `main` (PR #78).

  How v1.0 went (target 2026-12-15; owner, 2026-12-13: M12, the patient's Account page, added to v1.0, so the release
  moves from 2026-12-14 to 2026-12-15; earlier that day it was moved from 2026-12-20, to send CVs). Every Nice item moved to the PRD "Later" list; a show/hide password button added as Must
  (M10). Triage, host and day plan **approved by the owner on 2026-12-11**, with the owner's
  changes: free hosting, Resend by HTTP API, a nightly reset of everything by a GitHub Actions schedule, F-08
  trimmed, the /book overlap mark as Nice. Sizes: S = half a day or less, M = about one PR or one day, L = more.

  **Host (owner's choice, 2026-12-11): free tier.** Render Free web service (Docker, Singapore) + Neon Free
  (PostgreSQL, Singapore) + Render Key Value Free (Redis for Sidekiq and the cache). Hetzner + Kamal 2 is the
  fallback: `config/deploy.yml` stays, not deleted. Sidekiq runs **embedded in Puma** (`Sidekiq.configure_embed`,
  concurrency 1–2, Puma in single mode, 512 MB). **One database:** no separate Solid Cache and Solid Cable databases;
  Action Cable on `async`, the cache on Redis. Known costs of free: the web service sleeps after 15 minutes (the
  first visit can wait about a minute; the README says so), Neon's compute is capped at 0.25 CU, and Key Value Free
  keeps no data across a restart, so a queued job can be lost (see M1). ADR-0008 records the choice and the upgrade
  path (Render paid, or Hetzner + Kamal).

  | # | Must v1.0 | Size | Day |
  |---|---|---|---|
  | M6 | Public repository: gitleaks scan of the whole history (**done 2026-12-11: no leaks**, no key or `.env` file ever committed; `.gitleaks.toml`, `docs/release.md` "Secret scan"), the machine path out of `docs/design/README.md` | S | 11 |
  | M1 | **Done in PR #62 (merged 2026-12-11).** Stop budget for Render's 30 s shutdown delay added in PR #63 (2026-12-12). Production config for the free host: SSL, `config.hosts`, `APP_URL` (mailer links too), the Gemini key from ENV, one database (Neon: pooled vs direct connection, prepared statements, migrations), Cable `async`, Sidekiq embedded in Puma; what happens to a `pending` summary whose job is lost, and how it recovers | M | 11 |
  | M2 | **Done in PR #62 (merged 2026-12-11).** `rate_limit` on the Redis cache store: the fixed window checked on that store (with M1) | S | 11 |
  | M3 | **Live on 2026-12-12: https://previsit-18hg.onrender.com, checked by the advisor on 2026-12-12:** patient → intake form → AI summary (Sidekiq inside Puma + Gemini) → doctor passes; Schedule, VI/EN, `/sidekiq` 404 pass. The sign-in rate limit failed that check (13 wrong passwords, none limited): `remote_ip` was Cloudflare's edge. **Fixed in PR #68** (Cloudflare's ranges as trusted proxies, ADR-0008); `script/check_rate_limits.sh` gave 4 PASS on production, and the advisor confirmed it on 2026-12-12 (tries 1-10: 422, tries 11-12: "Too many tries"). PRs #64 (render.yaml from `develop`, CI-gated deploys, seeds at boot), #65 (Free refuses `maxShutdownDelaySeconds`), #66 (Render's `dockerCommand` replaces the ENTRYPOINT; Render sets `WEB_CONCURRENCY=1`, forced back to single mode). First boot: entrypoint 14 s (seeds 2.8 s), then Puma listening about 8 s later. First deploy: Render service from the Dockerfile, Neon, Key Value, env vars, demo seeds, `DEMO_LOGIN=1`, a new `DEMO_PASSWORD` (not `previsit-demo-2026`, which is in the public repository) | L | 12 |
  | M4 | **Done. Live on 2026-12-13, checked by the advisor and the owner:** sign up gives an email in Gmail's Primary tab at once, from `no-reply@mail.previsit.io.vn`, with links to `https://previsit.io.vn/vi/...`; confirm and sign in pass; forgot password gives an email and a new password works; Gmail shows SPF, DKIM and DMARC as PASS. `RESEND_API_KEY` set on Render, the domain Verified on Resend. Code in PR #69 (ADR-0009): the `resend` gem with HTTParty time limits, `ApplicationMailer.deliver_later_once` with an idempotency key, no crash without `RESEND_API_KEY`, onrender.com and www redirect to `APP_URL`. Email in production: Resend through its HTTP API (Render Free blocks SMTP ports 25, 465, 587), the owner's domain with its DNS records; the owner enters the API key in their own terminal | M | 13 |
  | M5 | **Done: merged 2026-12-13 (PR #71), first run by hand on production at 07:45 Vietnam time: `users: 6 → 5, sessions: 5 → 0, appointments: 11 → 5`, in 108.8 s** (1.6 s on CI: every seed insert crosses from GitHub's runner to Neon in Singapore, and the TRUNCATE lock holds the tables meanwhile, at 03:17 when nobody is there; faster seeds are in the PRD "Later" list). `bin/rails demo:reset` (`DemoReset`): `TRUNCATE` of every table of the app (not `schema_migrations`, `ar_internal_metadata`; no `RESTART IDENTITY`, so an old sign-in cookie never matches a new session) and the seeds again, in one transaction; refused in production without `SEED_DEMO=1`; database only (no job, no email, no cache; CI rehearses it in production mode with no `REDIS_URL` and its Redis stopped); the log gives every table's row count before and after, numbers only (`users: 7 → 5, ...`). `.github/workflows/demo-reset.yml`: 03:17 Vietnam time (`17 20 * * *`), "Run workflow" by hand, `SECRET_KEY_BASE_DUMMY=1`, secrets `DEMO_RESET_DATABASE_URL` and `DEMO_PASSWORD`. An email for a deleted user is dropped (`ApplicationMailDeliveryJob`, `discard_on ActiveJob::DeserializationError`). The sign-up page says it. Note: GitHub turns scheduled workflows off after 60 days with no activity in the repository | M | 13 |
  | M8 | **Done: merged 2026-12-13 (PR #76)**, after the advisor's check on localhost (the three pages in EN and VI with their title, description and Open Graph and no robots tag; privacy, forgot password, `/account`, `/book`, check your email with noindex and no Open Graph). PRD F-08 trimmed: `SearchIndexing::ALLOWLIST` (home, sign in, sign up; by `controller#action`), `noindex` on every other page from the layout (a page added later is hidden until listed), each listed page with its own title and description in EN and VI and basic Open Graph (`og:url` without the query string, `og:image` `public/icon.png` 512×512, `og:locale` `en_US`/`vi_VN`); absolute URLs from `config.x.app_url` (APP_URL in production), never the Host header (spec with a forged Host). `docs/release.md` "Before sharing a link": Render Free's waiting page and its disallow-all `robots.txt` while asleep, so wake the app and refresh the preview with LinkedIn Post Inspector | S–M | 13 |
  | M9 | **Done: merged 2026-12-13 (PR #72)**, after the advisor's check (EN/VI, desktop and 375px) and four fixes so the page promises nothing more than the truth (answers filtered from the log by name too, with a spec reading the real log line; Render logs 7 days, Resend 30 days, Neon restore up to 6 hours, from their docs): `/en/privacy`, `/vi/privacy` (`PrivacyController`, public), linked from every footer. What is stored (the account, appointments and forms, the browser and IP address of each sign-in, the host's logs with no form answer, email or password), who processes it (Render and Neon in Singapore, through Cloudflare; Resend from Tokyo; Google for the AI summary, the story only), the two cookies by their real names (`_previsit_session`, BR-063; `session_id`), the nightly reset (BR-064), rate-limit counters at most 1 hour, questions on GitHub Issues. Owner's choices 2026-12-13: text in `en.yml` / `vi.yml`, GitHub Issues as the contact, the IP and browser kept and said | S | 13 |
  | M10 | **Done: merged 2026-12-13 (PR #73)**, after the advisor's check in the browser (behavior, focus, caret, keyboard, padding, 375px) and two fixes: the icon is picked by CSS from `aria-pressed` (an `<svg>` has no `hidden` property, so JavaScript could not), and the confirmation field's button has its own name ("Show password confirmation" / "Hiện mật khẩu nhập lại"). a show/hide button on all 5 password fields (sign in, sign up ×2, new password ×2), `shared/_password_field.html.slim` and `password_toggle_controller.js`: a fixed label ("Show password" / "Hiện mật khẩu") and `aria-pressed` (advisor, 2026-12-13: not a label that changes too), hidden until the controller connects, the focus kept in the field on a click and on the button from the keyboard, the caret put back, `type="password"` again before sending and before Turbo's cache, spell check and auto-capitalization off, `pr-12` so the text stays clear of the 44px button, `autocomplete` unchanged. First system specs: `capybara` + `selenium-webdriver` (test group, owner's choice A), headless Chrome; pending outside CI when Chrome cannot start, failing on CI | S | 13 |
  | M11 | **Done: merged 2026-12-13 (PR #74)**, after the advisor's check on localhost (Tab and focus ring, Esc returns the focus, click outside, the card over the content and inside narrow desktop widths, 375px, EN/VI, the doctor's header unchanged). The patient's header shows a circle with the first letter and a short name, which opens a card with the full email, Account (M12) and Sign out; the same block in the phone menu. `<details>` disclosure plus `disclosure_controller.js` (Esc, click outside, `turbo:before-cache`); `aria-label` with the full email (WCAG 2.5.3); the letter is a whole grapheme. The phone menu's own Esc stays in the PRD "Later" | S | 13 |
  | M12 | **Done: merged 2026-12-13 (PR #75)**, added to v1.0 by the owner that day. `/:locale/account`: the email read-only, the display name (`users.display_name`, BR-065: NFC, Unicode trim, blank → NULL, at most 40 characters, no `\p{Cc}`/`\p{Cf}`, `users_display_name_check`), Save, the BR-064 notice. A doctor gets a 404 (`AccountPolicy::Scope`), a visitor signs in and comes back; strong params take only `display_name`; the shared demo patients (`DemoAccounts`, by exact email) are read-only. The header shows the name; the doctor's pages still show the email. The advisor's first check found "saved" with nothing stored: the dev server predated the migration (restart `bin/dev` after a migration); passed on the second check, 375px EN/VI too | M | 13 |
  | M7 | **Done: merged 2026-12-13 (PR #77)**, after the advisor read the README rendered on GitHub. README for a one-minute read: the demo link, "the first visit may take up to a minute", "Try as a patient / doctor", features, 5 screenshots (4 EN at 1280×800, the booking page in VI at 375px; all "Demo data") taken by `script/screenshots.rb`, a Mermaid architecture, decisions with ADR links, security, run and test locally, known limitations, "How this was built". ADR-0006 (Sidekiq, not Solid Queue). Seeds: patient2's EN form now has a story and three hand-written AI points (the doctor screenshot); patient1's EN form keeps no story (BR-053); the failed `timeout` example is gone. Production checks run the same day: Cloudflare ranges unchanged, rate limits 4 PASS on `https://previsit.io.vn` (the onrender.com address now 301s, so `docs/release.md` moved to the domain), gitleaks no leaks after allowlisting `wrong-pass-123` | M | 13 |

  **Nice items: all moved to the PRD "Later" list by the owner on 2026-12-13** (the `/book` overlap mark,
  `request_authentication` with GET only, the language switch keeping URL parameters, the start page after sign in by
  role, the Schedule's reason for a week past 30 days, mailer previews, the fixed "call 115" line, the `/book` live
  region, 24×24 targets, a `/book` strip from today).

  After v1.0: everything else in the PRD "Later" list. `/sidekiq` stays unmounted on the demo: "Try as a doctor"
  makes any visitor a doctor, so "doctors only" would open the dashboard to everyone.

  | Day | Work | Owner |
  |---|---|---|
  | 11 Dec | #60 STATUS, M6, M1+M2 | — |
  | 12 Dec | M3 first deploy, M4 code, the 406 fix | Domain, Render, Neon, Resend |
  | 13 Dec | M5 nightly reset, M9 privacy page, M10 show/hide password | GitHub secrets for the reset; first reset by hand |
  | 13–14 Dec | M11 header, M12 Account page, M8 F-08 trimmed (in that order) | Reviews each PR; the advisor looks at each UI change on localhost:3000 before merge |
  | **15 Dec** | M7 README with screenshots (the new header and Account page) and ADR-0006, STATUS; the advisor checks production in EN and VI; release `v1.0.0` | Approves the notes |

## In progress

None: v1.0 is released.

## Next 3 tasks

1. Watch the nightly demo reset (see "Known issues"): check Actions after 03:17 Vietnam time for a run with the
   event `schedule`. Change nothing until the owner decides.
2. Production after the M7 merge: the new seeds reach the demo at the next nightly reset (the boot seeds only add
   missing rows). This waits on task 1.
3. The advisor checks production in EN and VI, the Render log for the rate-limit check (2026-12-13 02:57 UTC: no
   `ProductionCache`, no `ForwardedForWarning`), and the link preview (`docs/release.md`, "Before sharing a link").

## Known issues

- Scheduled run on 2026-12-13 did not fire; watching. `demo-reset.yml` on `develop` has the right cron
  (`17 20 * * *`, 03:17 Vietnam time), but Actions shows only the 3 runs started by hand (`workflow_dispatch`,
  2026-12-13 00:45, 03:42 and 03:57 UTC) and no `schedule` run. Nothing changed yet.

## Milestones

| Version | Content | Target date |
|---|---|---|
| Setup | Docs, repo, CI, Docker Compose | 2026-11-29 (done 2026-11-17) |
| v0.1 | Accounts, roles, slots, booking with no double booking | 2026-12-06 (released 2026-12-10, `v0.1.0`) |
| v0.2 | Intake form, AI pre-visit summary with Sidekiq, the doctor's appointment page | 2026-12-13 (released 2026-12-11, `v0.2.0`) |
| v1.0 | Deployed, README, demo accounts, search engines and sharing (PRD F-08) | 2026-12-15 (released 2026-12-13, `v1.0.0`; was 2026-12-20, then 2026-12-14) |

## Notes

- The local PostgreSQL inside WSL is disabled on purpose. The project uses PostgreSQL from Docker Compose, so anyone can run it with one command.
- The code lives in the WSL file system (`~/projects/previsit`), not on a Windows drive, for speed.
- 2026-12-07: the history of `develop` was rewritten twice (commit messages, then author names). Another clone must run
  `git fetch origin && git switch develop && git reset --hard origin/develop`, not `git pull`. The two backup
  branches were deleted on 2026-12-10 at the owner's request (tips: `2e5dab9` before-rewrite, `65177f9`
  before-author-rewrite). The 25 merged local branches were deleted the same day, each checked against its PR.
- CI fix: the first `test` job run failed at `bin/rails db:test:prepare` because `db/schema.rb` did not exist yet (there are no migrations). The fix commits the empty initial `db/schema.rb`. Keep `db/schema.rb` in Git; CI loads it.
- Branch protection: the `protect-develop` ruleset protects the default branch (`develop`). It blocks deletion and force pushes, requires a pull request and a linear history, and requires the `test`, `lint`, `scan_js` and `scan_ruby` checks to pass. All work goes through a branch and a PR. To rewrite history on `develop`, the ruleset must be turned off for a moment and then turned on again.
- `scan_ruby` can fail on a PR that changes no code: `bundler-audit` checks `Gemfile.lock` against advisories published **after** the last run. On 2026-12-07 this blocked every PR until PR #16.
- Dependabot: #12 (`image_processing` 2.x) was closed by Dependabot after PR #16 removed the gem. #13 (`puma` 8.1.2 → 8.1.4, includes two security fixes) was merged.
- 2026-12-07: `docker` was not reachable from WSL (Docker Desktop not running, or WSL integration off). Start Docker Desktop before `docker compose up -d`.
