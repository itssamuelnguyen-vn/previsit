# PreVisit — Data model

| | |
|---|---|
| **Status** | Draft. `appointments`, `intake_forms` and `visit_summaries` are decided. `doctors` and `availability_slots` are not designed yet. |
| **Date** | 2026-11-29 |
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
    users ||--o{ appointments : "books (patient)"
    availability_slots ||--o{ appointments : "has (max 1 booked)"
    appointments ||--o| intake_forms : "has"
    intake_forms ||--|{ visit_summaries : "has (one per version)"
```

## Tables

### users

Created by the Rails 8 authentication generator, plus `role`.
**To verify:** when we run the generator, check that the column names below match what it creates.

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `email_address` | string | no | | Unique index (from the generator) |
| `password_digest` | string | no | | From the generator |
| `role` | string | no | | `patient` or `doctor` (BR-001) |

**Constraints**

- Check `users_role_check`: `role IN ('patient', 'doctor')` (BR-001, ADR-0003)

### doctors, availability_slots

Not designed yet (milestone v0.1, BR-010 to BR-013). `appointments.availability_slot_id` points to `availability_slots.id`.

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

### intake_forms

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `appointment_id` | bigint | no | | FK → `appointments`, unique |
| `answers` | jsonb | no | `{}` | Form fields (BR-041), read with `store_accessor` |
| `version` | integer | no | `1` | +1 on each edit (BR-044) |
| `last_submitted_at` | datetime | no | | Updated on every submit and edit. Used for "late" (BR-042) |
| `red_flags` | string array | no | `[]` | Red flag keywords that matched at the last submit or edit (BR-054) |
| `created_at`, `updated_at` | datetime | no | | `created_at` = time of the first submit |

**Indexes**

- Unique index on `appointment_id`: one form per appointment (BR-040).

**Constraints**

- Check `intake_forms_answers_required_check`: every required field of BR-041 (main symptom, when it started, severity) has a value in `answers`:
  ```sql
  COALESCE(answers ->> 'main_symptom', '') <> ''
  AND COALESCE(answers ->> 'symptom_start', '') <> ''
  AND COALESCE(answers ->> 'severity', '') <> ''
  ```
  This rejects a missing key, a JSON `null` and an empty string. The `COALESCE` matters: `answers ->> 'key'` is SQL `NULL` when the key is missing, `NULL <> ''` is `NULL`, and a CHECK constraint **passes** when its result is `NULL`.
  It does **not** catch a text with only spaces, a wrong type, a severity outside 1–10 or a text that is too long. Those are validated only in Ruby (ADR-0002).

**`answers` keys** (BR-041): `main_symptom`, `symptom_start`, `severity` (required), `current_medicines`, `allergies`, `other_notes` (optional).

**Why `red_flags` is stored but "late" is not:** `red_flags` is a record of what happened. It shows which warning the patient saw at that moment, and the doctor can filter by it. If the keyword list changes later, the old forms still show what the patient was told. "Late" is only a comparison of two times that are already stored, so storing it would only add a value that can get out of sync.

**Not in v1.0:** `form_version` (the version of the question set). There is one question set for now. It goes to the PRD "Later" list. It can be added later as a column with default `1`.

### visit_summaries

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `intake_form_id` | bigint | no | | FK → `intake_forms` |
| `intake_form_version` | integer | no | | The form version this summary was made from |
| `status` | string | no | `'pending'` | `pending`, `ready`, `failed` or `skipped` (BR-051) |
| `content` | text | yes | | The summary text, set when `ready` |
| `error_message` | text | yes | | Set when `failed`, cleared on retry |
| `created_at`, `updated_at` | datetime | no | | |

**Indexes**

- Unique index on `[intake_form_id, intake_form_version]`: one summary per form version (BR-057). The same index also serves "newest ready summary of this form" (sort by `intake_form_version`).

**Constraints**

- Check `visit_summaries_status_check`: `status IN ('pending', 'ready', 'failed', 'skipped')` (BR-051, ADR-0003)

## Derived values

| Value | Rule | Definition |
|---|---|---|
| Active appointment | BR-020 | `appointments.status = 'booked'` |
| Form is late | BR-042 | `last_submitted_at > slot start − 1 hour` |
| Form is locked | BR-043, BR-045 | `now ≥ slot start − 10 minutes`, or the appointment is cancelled |
| Summary the doctor sees | BR-059 | The `ready` summary of the form with the highest `intake_form_version` |
| Summary is stale | BR-059 | `visit_summaries.intake_form_version < intake_forms.version` |
| Current summary status | BR-051 | Status of the summary where `intake_form_version = intake_forms.version` |

## Lifecycles

### Submit or edit the form

In **one** database transaction:

1. Check the form is not locked (BR-043, BR-045).
2. Save `answers`. Set `version` to 1 for a new form, or add 1 for an edit. Set `last_submitted_at` to now.
3. Run the red flag check and overwrite `red_flags` (BR-054).
4. Create a `visit_summaries` row: `status = 'pending'`, `intake_form_version` = the new `version` (BR-050).

After the transaction **commits**, enqueue the summary job with the **summary id**.

If two edits of the same form arrive at the same time, both try to create a summary for the same version. The unique index rejects one of them, and its whole transaction is rolled back.

### Summary job

1. Load the summary by id.
2. If the summary is not `pending` (for example, the same job ran twice): write a log line and stop. No LLM call (BR-057).
3. If `intake_forms.version > intake_form_version`: set the status to `skipped` and stop. No LLM call (BR-058).
4. Send only the form answers to the LLM (BR-055).
5. Success: save `status = 'ready'` and `content` with a **conditional update**, only if the status is still `pending` (`WHERE id = ? AND status = 'pending'`). If 0 rows change, another run already finished: discard the result (BR-057, ADR-0002).
6. Error: retry up to 3 times with backoff. After that: `status = 'failed'`, save `error_message` (BR-052).

### Retry (doctor)

`failed` → `pending`, clear `error_message`, enqueue the job again with the same summary id. No new row (BR-052).

Allowed only for the `failed` summary of the **current** form version, and only by the **doctor of the appointment**. The Pundit policy enforces both (ADR-0002).

### Status flow

```mermaid
stateDiagram-v2
    [*] --> pending: form submit/edit
    pending --> ready: LLM success
    pending --> failed: 3 retries failed
    pending --> skipped: newer form version exists
    failed --> pending: doctor presses Retry
```

## Open questions

1. **`symptom_start` type.** Is it free text ("3 days ago") or a date?
2. **`doctors` and `availability_slots`.** Is there a separate `doctors` table, or is a doctor a `users` row with `role = 'doctor'`? Which constraints enforce BR-012 (no overlapping slots)?
3. **BR-022 and BR-023** (max 3 upcoming appointments, no two at the same time): database or Ruby only?
