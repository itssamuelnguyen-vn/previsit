# ADR-0002: Editable intake form with one summary per form version

- Status: **Deferred** (2026-12-10, owner's decision). See "Deferred" below.
- Date: 2026-12-07

## Deferred (2026-12-10)

**Why.** v0.1 was released 4 days late, and v0.2 (target 2026-12-13) had 3 days left. The project rule is to cut
scope, not time. Editing the form is what makes versions, `skipped`, "stale" and the race between two edits
necessary, so it was the biggest part of v0.2 that could go.

**What v0.2 builds instead** (the fallback named under "Alternatives considered"): the patient sends the form
**once** and cannot edit it. One form, one summary. With answers that never change, the out-of-order problem in
"Context" cannot happen, so no version is needed.

| Point of the decision below | In v0.2 |
|---|---|
| 1. `intake_forms.version` | Not built |
| 2. A new summary per submit or edit, in the same transaction | One summary, created `pending` in the submit's transaction |
| 3. Unique index on `[intake_form_id, intake_form_version]` | Unique index on `intake_form_id`: one summary per form (BR-057) |
| 4. Enqueue after commit, with the summary id | **Still applies** |
| 5. A job whose summary is not `pending` stops | **Still applies** (a job can run twice) |
| 6. `skipped` for an older version | Not built (BR-058 deferred) |
| 7. Every status change is a conditional update | **Still applies** (two runs, two Retry clicks) |
| 8. Retry only for the current version's `failed` summary, only by the appointment's doctor | Retry for the form's `failed` summary, only by the appointment's doctor |
| 9. Newest `ready` summary by version, "stale" mark | Not built (BR-059 deferred): there is one summary |
| 10. "Late" computed, not stored; `red_flags` stored | **Still applies** ("late" from `intake_forms.created_at`) |

**How to bring it back later.** A new migration adds `intake_forms.version` (integer, NOT NULL, default 1) and
`last_submitted_at`, adds `visit_summaries.intake_form_version` (default 1, so the existing rows become version 1),
and replaces the unique index on `intake_form_id` with one on `[intake_form_id, intake_form_version]`. Then the
form gets an edit action, the job gets the version check (point 6) and the doctor's page the "stale" mark (point 9).
Points 4, 5 and 7 are already in place, so the work is the edit path and the two new states. When that is done,
this ADR goes back to Accepted, and BR-044, BR-058 and BR-059 come back.

The rest of this ADR is the design as accepted on 2026-12-07.

## Context

The patient can edit the intake form until 10 minutes before the visit (BR-043, BR-044).
Each submit or edit needs an AI summary, made by a background job (BR-050).

This creates some problems:

- **Jobs can finish in the wrong order.** The patient submits (version 1) and edits a minute later (version 2).
  The LLM call for version 1 is slow, so it finishes **after** the call for version 2.
  If both jobs write into the same summary row, the doctor sees the old summary for the new answers.
- **Jobs can run twice.** Sidekiq retries a job when it fails, and a job can also run again after a crash.
  A second run must not create a second summary (BR-057).
- **LLM calls can fail.** The doctor must see the status and be able to retry (BR-051, BR-052).
- **The doctor needs something to read**, even while a new summary for the latest edit is still `pending`.

## Decision

1. `intake_forms.version` starts at 1 and goes up by 1 on each edit.
2. Each submit or edit creates a **new** `visit_summaries` row with `status = 'pending'` and
   `intake_form_version` set to the new form version.
   This happens **in the same database transaction** as the form change.
3. A **unique index** on `[intake_form_id, intake_form_version]` allows only one summary per form version (BR-057).
   The database enforces idempotency. Ruby code does not have to remember it.
4. The job is enqueued **after the transaction commits**, with the **summary id** as its only argument.
   - If we enqueue before the commit, the job can start before the row is visible, or the transaction can roll back
     and leave a job for a row that does not exist.
5. When the job starts and its summary is **not `pending`** (for example, the same job runs twice and the summary
   is already `ready` or `skipped`), the job writes a log line and exits. It does not call the LLM (BR-057).
6. When the job starts and the form already has a newer version, the job sets the summary to `skipped`
   and does **not** call the LLM (BR-058). This saves free-tier quota.
7. **Every status change is a conditional update** on the status we expect:
   - `pending` → `ready`, `failed` or `skipped`: `UPDATE ... WHERE id = ? AND status = 'pending'`
   - `failed` → `pending` (Retry): `UPDATE ... WHERE id = ? AND status = 'failed'`

   If 0 rows change, someone else already changed the status, so the code stops.
   For the LLM result this means the job discards it. For Retry it means the job is not enqueued again.
   - The check in point 5 alone is not enough: two runs can both see `pending` at the start,
     because the LLM call takes seconds. The conditional update closes this gap in the database.
     Without it, a duplicate run could also write `failed` over a `ready` summary.
8. **Retry** (BR-052) is allowed only for the `failed` summary of the **current** form version,
   and only by the **doctor of the appointment**. The Pundit policy enforces both.
   A retry on an older version would only end as `skipped`, so it is not offered.
9. The doctor sees the `ready` summary with the **highest form version**, not the newest by time (BR-059).
   If its version is older than the form's current version, it is shown as **stale**.
10. Values that come from two stored values are **computed, not stored**: "late" (BR-042) and "stale" (BR-059).
    `red_flags` **is** stored, because it records what the patient was warned about at that moment (BR-054).

Choosing by **version** (point 9) solves the out-of-order problem:
if the version 1 job finishes last, its summary still has version 1, and the doctor still sees version 2.

## Alternatives considered

- **One summary row per form, updated in place.** Simpler: no versions, no `skipped`.
  Rejected because a slow old job can overwrite a newer summary, and we lose the history.
  To make it safe we would need a version check anyway.
  *This is the fallback if v1.0 runs out of time*: one row, and the job writes only if the form version did not change.
  If we fall back, we will write a new ADR that supersedes this one.
- **Lock the form while a summary is `pending`.** Rejected. The patient cannot fix a typo, and a failed LLM call
  could block the form for a long time.
- **Make the summary during the web request.** Rejected. The patient waits for the AI (breaks BR-050),
  and an LLM error would break the form submit.
- **Cancel the old job when the form changes.** Rejected. Sidekiq has no simple way to cancel an enqueued job.
  Checking the version when the job starts (point 5) gives the same result with less code.
- **Store "late" and "stale" as columns.** Rejected. They can get out of sync with the times and versions they come from.

## Consequences

### Positive

- Idempotency is enforced by the database (unique index), even with retries and many Sidekiq processes.
- Out-of-order jobs cannot show the wrong summary.
- We keep every summary, so we can see what the doctor was shown and when.
- The doctor always has something to read: the last `ready` summary, marked stale if needed.

### Negative

- More states to handle: `skipped`, and "stale" in the doctor's view. Each needs tests.
- More rows: one summary per edit. This is fine for a small clinic app.
- Two edits at the same moment: one of them fails on the unique index, and its whole transaction is rolled back.
  The code must rescue `ActiveRecord::RecordNotUnique` **outside** the transaction and ask the patient to try again.
  (In PostgreSQL, after an error, the rest of that transaction cannot run any query.)

## Related

- `docs/business-rules.md`: BR-042 to BR-045, BR-050 to BR-059
- `docs/architecture/data-model.md`: `intake_forms`, `visit_summaries` and the lifecycles
- ADR-0001: same idea, let the database enforce the rule
