# PreVisit — Data model

| | |
|---|---|
| **Status** | Decided. All v1.0 tables are designed. |
| **Date** | 2026-12-07 |
| **Related** | [Business rules v0.3](../business-rules.md), [ADRs](../adr/) |

## Conventions

- All times are `datetime` columns stored in **UTC** and shown in `Asia/Ho_Chi_Minh` (BR-014).
- Enums are **string** columns with a **check constraint** that lists the allowed values (ADR-0003). They are never integers.
- Check constraints are named `<table>_<column>_check` (the PostgreSQL style), and the migrations pass the same name with `name:`.
- Every `*_id` column is `NOT NULL` with a **foreign key**, unless the table says otherwise.
- Important rules are enforced in the database too, not only in Ruby. Each constraint below names its rule.
- Some values are **derived** (computed when needed, never stored): see [Derived values](#derived-values).

## Diagram

```mermaid
erDiagram
    users ||--o| doctor_profiles : "has (doctor only)"
    users ||--o{ availability_slots : "offers (doctor)"
    users ||--o{ appointments : "books (patient)"
    availability_slots ||--o{ appointments : "has (max 1 booked)"
    appointments ||--o| intake_forms : "has"
    intake_forms ||--|| visit_summaries : "has one"
```

## Tables

### users

Created by the Rails 8 authentication generator, plus `role`. Column names checked against the generator on 2026-12-07.

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `email_address` | string | no | | Unique index (from the generator) |
| `password_digest` | string | no | | From the generator |
| `role` | string | no | `'patient'` | `patient` or `doctor` (BR-001). Doctors are created by the seed script |
| `confirmed_at` | datetime | yes | | Set when the email is confirmed (BR-002, BR-008). `NULL` = cannot sign in (ADR-0005) |
| `display_name` | string | yes | | The patient's own display name (BR-065). `NULL` = not set: the header shows the part of the email before "@". Shown to the patient only, never to the doctor, never sent to the LLM (BR-055) |
| `created_at`, `updated_at` | datetime | no | | |

**Constraints**

- Check `users_role_check`: `role IN ('patient', 'doctor')` (BR-001, ADR-0003)
- Check `users_display_name_check`: `display_name IS NULL OR char_length(display_name) BETWEEN 1 AND 40` (BR-065). The model trims the name, turns a blank one into `NULL` and counts characters after NFC first

**One account per email** is enforced only by the unique index on `email_address`. There is no uniqueness validation, so the sign-up page never says that an email is taken (BR-007, ADR-0005).

**Confirmation token**: `generates_token_for :email_confirmation, expires_in: 24.hours` from `[email_address, confirmed_at]`; signed, not stored, usable once.

There is **no `doctors` table**. A doctor is a `users` row with `role = 'doctor'` (BR-001).
Data that only doctors have lives in `doctor_profiles`.

### doctor_profiles

One profile per doctor (1-to-1 with `users`).

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `user_id` | bigint | no | | FK → `users`, unique |
| `display_name` | string | no | | Name patients see when they choose a doctor, e.g. "Lan Pham (demo)", with no title: views add "Dr." / "BS." from the locale. Fake names only (BR-060) |
| `specialty` | string | no | | A code: `general_practice`, `pediatrics` or `dermatology` (ADR-0003). Views show the name from the locale files (`specialties.<code>`), like the title |
| `bio` | text | yes | | |
| `created_at`, `updated_at` | datetime | no | | |

**Indexes**

- Unique index on `user_id`: at most one profile per user.

**Check constraints**

- `doctor_profiles_specialty_check`: `specialty IN ('general_practice', 'pediatrics', 'dermatology')`. A new specialty
  needs a migration, the enum in `DoctorProfile` and a name in `en.yml` and `vi.yml`.

The user must have `role = 'doctor'`. A check constraint cannot look at another table, so this is validated in Ruby only.

**`display_name` never goes to the LLM (BR-055).** The code that builds the LLM prompt reads only the intake form answers. It must not read `display_name`, or any other column of `doctor_profiles` or `users`.

### availability_slots

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `doctor_id` | bigint | no | | FK → `users`. The user must be a doctor (validated in Ruby) |
| `starts_at` | datetime | no | | UTC. Minute :00 or :30 (BR-010) |
| `deleted_at` | datetime | yes | | Set when the doctor deletes the slot (soft delete, BR-013) |
| `created_at`, `updated_at` | datetime | no | | |

There is no `ends_at`. Every slot is 30 minutes, so the end is derived: `starts_at + 30 minutes` (BR-010).

**Indexes**

- Partial unique index on `[doctor_id, starts_at]` `WHERE deleted_at IS NULL`: no overlapping **active** slots for one doctor (BR-012).
  Deleted slots are not in the index, so a doctor can delete a 9:00 slot and create a new 9:00 slot. Same idea as ADR-0001.
  The same index also serves "active slots of this doctor, sorted by time".

**Constraints**

- Check `availability_slots_starts_at_check`: `starts_at` is on the 30-minute grid (BR-010):
  ```sql
  EXTRACT(MINUTE FROM starts_at) IN (0, 30) AND EXTRACT(SECOND FROM starts_at) = 0
  ```
  `EXTRACT(SECOND ...)` includes the fractions of a second, so `= 0` also rejects microseconds.
  `Asia/Ho_Chi_Minh` is UTC+7, a whole number of hours, so :00 and :30 in UTC are also :00 and :30 in the clinic.

**Why a unique index is enough for BR-012:** two 30-minute slots on a :00/:30 grid either start at the same time or do not overlap at all. So "no overlap" is the same as "no two slots with the same start". This is true **only because of the grid**, so the grid check above is part of BR-012 too.
If slot length becomes variable, this is no longer true and we need a PostgreSQL exclusion constraint (PRD "Later").

**Soft delete (BR-013).** Slots are never deleted from the table. "Delete" sets `deleted_at`.

- Why: cancelled appointments stay forever (BR-024), and they point to their slot with a foreign key.
  A real `DELETE` would fail on that foreign key, even when the slot has only cancelled appointments.
- Active slots: the explicit scope `AvailabilitySlot.active` (`where(deleted_at: nil)`).
  **No `default_scope`.** A default scope also applies to associations and to every query, so
  `appointment.availability_slot` would return `nil` for a deleted slot, and the history would break.
  Every query that needs active slots says `.active` on purpose.
- Deleting and booking both lock the slot row first. See [Book a slot](#book-a-slot) and [Delete a slot](#delete-a-slot).

### appointments

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `availability_slot_id` | bigint | no | | FK → `availability_slots` |
| `patient_id` | bigint | no | | FK → `users` |
| `status` | string | no | `'booked'` | `booked` or `cancelled` (BR-024) |
| `cancelled_at` | datetime | yes | | Set when the appointment is cancelled |
| `created_at`, `updated_at` | datetime | no | | |

**Indexes**

- Partial unique index on `availability_slot_id` `WHERE status = 'booked'`. A slot can have at most one active appointment, even when two requests arrive at the same time (BR-020, ADR-0001). Cancelled appointments don't count, so the slot can be booked again (BR-031).
- Index on `patient_id`.

**Constraints**

- Check `appointments_status_check`: `status IN ('booked', 'cancelled')` (BR-024, ADR-0003)
- Check `appointments_cancelled_at_check`: `(status = 'cancelled') = (cancelled_at IS NOT NULL)`. A booked appointment has no `cancelled_at`, and a cancelled one always has it.

Rows are never deleted (BR-024).

**BR-022 and BR-023 are checked in Ruby, not in the database.**
BR-022: at most 3 upcoming active appointments. BR-023: no two active appointments at the same time.

- Inside the booking transaction, lock the patient row (`patient.lock!`, which is `SELECT ... FOR UPDATE`), then check both rules, then insert. See [Book a slot](#book-a-slot).
  Two bookings by the same patient wait for each other, so they cannot both pass the check.
- **Why not the database:** if a race breaks these rules, the harm is low: the patient has one appointment too many and can cancel it.
  BR-020 (double booking) is different: two patients would come for the same slot, so it is enforced by the database (ADR-0001).
- **Rejected:** copying `starts_at` into `appointments` to put a unique index on `[patient_id, starts_at]` for BR-023.
  It duplicates data that already lives in `availability_slots`, and the two copies could get out of sync.
  BR-022 (a count) cannot be enforced by an index at all.

### intake_forms

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `appointment_id` | bigint | no | | FK → `appointments`, unique |
| `answers` | jsonb | no | `{}` | Form fields (BR-041), read with `store_accessor` |
| `locale` | string | no | | `en` or `vi`: the language of the request that sent the form (BR-073). The job writes the summary in it |
| `red_flags` | string array | no | `[]` | Codes of the red flags that matched when the form was sent: `chest_pain`, `trouble_breathing`, `fainting`, `heavy_bleeding` (BR-054). Codes, not words, so both languages can name them |
| `created_at`, `updated_at` | datetime | no | | `created_at` = the time the form was sent; used for "late" (BR-042) |

The form is sent once and never edited (BR-043; ADR-0002 Deferred on 2026-12-10). There is no `version` and no
`last_submitted_at`: ADR-0002, "How to bring it back later", says how to add them.

**Indexes**

- Unique index on `appointment_id`: one form per appointment (BR-040). Two sends at the same moment: the second
  insert fails on it (`RecordNotUnique`, rescued outside the transaction: "this form was already sent").

**Constraints**

- Check `intake_forms_locale_check`: `locale IN ('en', 'vi')` (BR-073, ADR-0003), the same two locales as the URL
  (ADR-0004).
- Check `intake_forms_red_flags_check`: `red_flags <@ ARRAY['chest_pain', 'trouble_breathing', 'fainting',
  'heavy_bleeding']`: only known codes (BR-054). The keyword lists live in `IntakeForm::RED_FLAGS`.
- Check `intake_forms_answers_required_check`: every required field of BR-041 (main symptom, when it started, severity) has a value in `answers`:
  ```sql
  COALESCE(answers ->> 'main_symptom', '') <> ''
  AND COALESCE(answers ->> 'symptom_start', '') <> ''
  AND COALESCE(answers ->> 'severity', '') <> ''
  ```
  This rejects a missing key, a JSON `null` and an empty string. The `COALESCE` matters: `answers ->> 'key'` is SQL `NULL` when the key is missing, `NULL <> ''` is `NULL`, and a CHECK constraint **passes** when its result is `NULL`.
  It does **not** catch a text with only spaces, a wrong type, a severity outside 1–10 or a text that is too long. Those are validated only in Ruby.
- Check `intake_forms_symptom_start_check`: `symptom_start` is one value from a fixed list (BR-041):
  ```sql
  answers ->> 'symptom_start' IN ('today', '1_3_days', '4_7_days', '1_4_weeks', 'over_1_month')
  ```
  A missing key gives `NULL`, and `NULL IN (...)` is `NULL`, so this check passes. The required check above catches the missing key.
  In Ruby: `validates :symptom_start, inclusion: { in: [...] }`, with the same list.

**`answers` keys** (BR-041): `main_symptom`, `symptom_start`, `severity` (required), `current_medicines`, `allergies`, `other_notes` (optional).
`symptom_start` is one of `today`, `1_3_days`, `4_7_days`, `1_4_weeks`, `over_1_month`.

**Why `red_flags` is stored but "late" is not:** `red_flags` is a record of what happened. It shows which warning the patient saw at that moment, and the doctor can filter by it. If the keyword list changes later, the old forms still show what the patient was told. "Late" is only a comparison of two times that are already stored, so storing it would only add a value that can get out of sync.

**Not in v1.0:** `form_version` (the version of the question set). There is one question set for now. It goes to the PRD "Later" list. It can be added later as a column with default `1`.

### visit_summaries

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `intake_form_id` | bigint | no | | FK → `intake_forms`, unique |
| `status` | string | no | `'pending'` | `pending`, `ready` or `failed` (BR-051) |
| `content` | text | yes | | The summary text, set when `ready`, in the form's `locale` (BR-073) |
| `error_code` | string | yes | | Set when `failed`, cleared on retry (BR-052): `rate_limited`, `timeout`, `unavailable`, `not_configured`, `rejected`, `empty_response`, `unexpected`. A code, not the provider's message: the doctor's page translates it. The original error goes to the log (never the prompt or the answer) |
| `llm_calls` | integer | no | `0` | LLM calls made in this round, 0 to 4 (BR-052). Counted here, not in the job: a retry waiting in Redis can be lost, and a job enqueued again starts its own count from 1 (ADR-0008). The doctor's Retry sets it back to 0 |
| `created_at`, `updated_at` | datetime | no | | |

**Indexes**

- Unique index on `intake_form_id`: one summary per form (BR-057).

**Constraints**

- Check `visit_summaries_status_check`: `status IN ('pending', 'ready', 'failed')` (BR-051, ADR-0003)
- Check `visit_summaries_error_code_check`: `error_code` is one of the codes above.
- Check `visit_summaries_content_check`: `(status = 'ready') = (content IS NOT NULL)`.
- Check `visit_summaries_error_code_presence_check`: `(status = 'failed') = (error_code IS NOT NULL)`. Like
  `appointments_cancelled_at_check`: each state has exactly its own data.
- Check `visit_summaries_llm_calls_check`: `llm_calls BETWEEN 0 AND 4` (BR-052).

## Derived values

| Value | Rule | Definition |
|---|---|---|
| Slot end time | BR-010 | `availability_slots.starts_at + 30 minutes` |
| Active slot | BR-013 | `availability_slots.deleted_at IS NULL` (scope `AvailabilitySlot.active`) |
| Active appointment | BR-020 | `appointments.status = 'booked'` |
| Form is late | BR-042 | `intake_forms.created_at > slot start − 1 hour` |
| Form can no longer be sent | BR-043, BR-045 | `now ≥ slot start − 10 minutes`, or the appointment is cancelled, or the form exists already |

## Lifecycles

### Book a slot

In **one** database transaction:

1. Lock the slot row (`slot.lock!`), then the patient row (`patient.lock!`).
2. Check the slot is active (`deleted_at IS NULL`, BR-013) and starts in 1 hour or more (BR-021).
3. Check BR-023, then BR-022.
4. Insert the appointment with `status = 'booked'`.

Code: `Appointment.book(slot:, patient:)`. A refused booking returns an unsaved appointment with one error that says
why. Race specs with real threads: `spec/models/booking_race_spec.rb`.

Rescue `ActiveRecord::RecordNotUnique` **outside** the transaction: another patient booked the slot first (BR-020, ADR-0001).

Always lock in the same order, **slot first, then patient**. Two transactions that take the same locks in a different order can deadlock.

### Delete a slot (doctor)

In **one** database transaction:

1. Lock the slot row (`slot.lock!`).
2. Check the slot has no `booked` appointment (BR-013).
3. Set `deleted_at` to now.

**Why both lock the slot:** without the lock, a booking can check "slot is active" while a delete checks "no booked appointment".
Both checks pass, and we get a booked appointment on a deleted slot. The partial unique index on `appointments` does not catch this.
With the lock, the second transaction waits, then sees the result of the first one.

### Cancel an appointment (patient)

In **one** database transaction:

1. Lock the appointment row (`appointment.lock!`, through `with_lock`, which also reloads it).
2. If it is already `cancelled` (a double click, a second tab), raise `Appointment::AlreadyCancelled`: the first
   `cancelled_at` stays, and the page says it was already cancelled instead of a second success.
3. Check the visit starts in 2 hours or more (BR-030); otherwise raise `Appointment::TooLateToCancel`.
4. Set `status = 'cancelled'` and `cancelled_at` to now. The row is never deleted (BR-024).

Only the appointment row is locked: cancelling checks no rule across rows. The slot is free again at once (BR-031),
because the partial unique index counts `booked` rows only. Code: `Appointment#cancel!`.

### Send the form (patient)

In **one** database transaction:

1. Check the form can still be sent (BR-043, BR-045).
2. Save `answers`, and `locale` = the locale of this request (`I18n.locale`, from the URL, ADR-0004) (BR-073).
3. Run the red flag check and save `red_flags` (BR-054).
4. Create a `visit_summaries` row with `status = 'pending'` (BR-050).

After the transaction **commits**, enqueue the summary job with the **summary id** (ADR-0002, point 4).

If the same form is sent twice at the same moment (two tabs, a double click), the unique index on
`intake_forms.appointment_id` rejects the second insert and its whole transaction is rolled back. Rescue
`RecordNotUnique` **outside** the transaction and say the form was already sent.

**Every status change is a conditional update** on the status we expect (ADR-0002):

| Change | Condition |
|---|---|
| `pending` → `ready` or `failed` | `WHERE id = ? AND status = 'pending'` |
| `failed` → `pending` (Retry) | `WHERE id = ? AND status = 'failed'` |

If 0 rows change, someone else already changed the status: **stop** and do nothing more.

### Summary job

1. Load the summary by id.
2. If the summary is not `pending` (for example, the same job ran twice): write a log line and stop. No LLM call (BR-057).
3. No story (the form's `other_notes` is blank): change the status to `ready` with `content` `""` (conditional) and stop. No LLM call (BR-053). Otherwise take one call: `llm_calls + 1` where the summary is `pending` and `llm_calls < 4`, in one conditional update that also sets `updated_at` (`VisitSummary#count_llm_call!`). If 0 rows change and the summary is still `pending`, every call was used by runs that were lost: `failed` with `unavailable`, no LLM call. Then send only the story to the LLM (BR-055), and ask for the points in the form's `locale` (BR-073). The digest line is not stored: the doctor's page makes it from the answers (`IntakeForm#digest`).
4. Success: change the status to `ready` and save `content` (conditional). If 0 rows change, another run already finished: discard the result (BR-057).
5. Retryable error (rate limit, timeout, outage): while `llm_calls < 4`, enqueue the job again after about 3, 18,
   then 83 seconds (`retry_job`, `SummarizeIntakeFormJob.wait_after`): at most 4 LLM calls, because ruby_llm's own
   retries are off, and counted in the database, so a lost retry does not give more. After that, change the status
   to `failed` and save `error_code` (conditional) (BR-052).
6. Permanent error (no key or a bad one, a refused request, an empty or filtered answer): `failed` at once, with
   its code.
7. Any other error: `failed` with `unexpected`, reported with `Rails.error.report`, so a summary never stays
   `pending` because of a bug. Sidekiq's own retries are off (`sidekiq_options retry: false`): only Active Job
   retries.

Code: `SummarizeIntakeFormJob`, `VisitSummaryWriter` (the only class that calls the LLM, ADR-0007). Every
conditional update sets `updated_at` by hand, because `update_all` skips Rails' timestamps.

### Retry (doctor)

`failed` → `pending`, or `pending` → `pending` when `updated_at` is more than 10 minutes ago (a lost job: the
queue was down when it was enqueued, or a worker was killed), in one conditional update that clears `error_code`,
sets `llm_calls` back to 0 (the doctor starts a new round of at most 4 calls) and sets `updated_at`. If 1 row changed, enqueue the job again with the same summary id. If 0 rows changed, do not
enqueue. No new row (BR-052). Code: `VisitSummary#retry!`.

Allowed only for a `failed` summary, and only by the **doctor of the appointment**. The Pundit policy enforces both.

### Enqueue again at boot (BR-052)

When Sidekiq starts inside Puma (`SIDEKIQ_EMBED=1`, `config/puma.rb`), every summary `pending` with `updated_at`
more than 10 minutes ago gets its job again: Key Value Free keeps no data across a restart (ADR-0008). Each one is
claimed first by a conditional update (still `pending` and still stale → `updated_at` now), so two boots enqueue it
once. `llm_calls` is kept: the job gets only the calls left. `ready` and `failed` summaries are never touched.
Code: `VisitSummary.requeue_stale!`.

### Status flow

```mermaid
stateDiagram-v2
    [*] --> pending: form sent
    pending --> ready: LLM success
    pending --> failed: 3 retries failed
    failed --> pending: doctor presses Retry
    pending --> pending: doctor presses Retry after 10 minutes (lost job)
```

## Open questions

None. All questions from the first draft are decided and recorded above.
