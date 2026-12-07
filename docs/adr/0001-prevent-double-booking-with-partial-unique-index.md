# ADR-0001: Prevent double booking with a partial unique index

- Status: Accepted
- Date: 2026-11-29

## Context

A doctor's availability slot can have only **one active appointment**.
But when a patient cancels, **another patient must be able to book the same slot again**.
(See `docs/business-rules.md`, BR-020.)

We keep cancelled appointments in the table (`status = 'cancelled'`, with `cancelled_at`).
So one slot can have many rows over time: several `cancelled` rows and at most one `booked` row.

This makes the rule hard to enforce:

- A **normal unique index** on `availability_slot_id` does not work.
  The old `cancelled` row is still in the table, so re-booking would fail.
- A **model validation only** is not enough.
  Two concurrent requests can both check "is this slot free?", both get "yes",
  and both insert a row. Validation has a gap between the check and the insert.

## Decision

Add a **partial unique index** in PostgreSQL. It only covers rows where `status = 'booked'`:

```ruby
add_index :appointments, :availability_slot_id,
          unique: true,
          where: "status = 'booked'",
          name: "index_appointments_on_slot_when_booked"
```

Cancelled rows are not in the index, so they never block a new booking.

We also keep a model validation, but only for a friendly error message in the normal case:

```ruby
validates :availability_slot_id,
          uniqueness: { conditions: -> { where(status: "booked") } },
          if: :booked?
```

The booking code rescues `ActiveRecord::RecordNotUnique` and shows
"This slot was just booked by someone else."
The rescue must be **outside** any `transaction do ... end` block: in PostgreSQL, after an error,
the rest of that transaction cannot run any query.

## Alternatives considered

- **Model validation only** — rejected. It has a race condition with concurrent requests.
- **Normal unique index on `availability_slot_id`** — rejected. It blocks re-booking after a cancellation.
- **Delete the row when an appointment is cancelled** — rejected. We lose the history
  of cancellations, and `cancelled_at` would have no place to live.
- **Pessimistic lock on the slot** (`slot.lock!` inside a transaction) — rejected.
  It works only if every code path remembers to take the lock.
  The database does not enforce it, so a new feature or a console command can break the rule.

## Consequences

### Positive

- The rule is **enforced at the database level**. No race condition, even with many app servers.
- We keep a full history of cancelled appointments.
- Re-booking after a cancellation works with no extra code.

### Negative

- Partial indexes are a PostgreSQL feature. **MySQL does not support them.**
  On MySQL we would need a generated column that is `availability_slot_id` when booked
  and `NULL` otherwise, with a unique index on that column.
- The code must rescue `ActiveRecord::RecordNotUnique`. If we forget, the user sees a 500 error.
- If we add a new "active" status later (for example `checked_in`),
  we must update the index condition, the validation and the check constraint together.

## Related

- `docs/architecture/data-model.md` — `appointments` table
- `docs/architecture/data-model.md` — `availability_slots` table: soft delete with a partial unique index on
  `[doctor_id, starts_at] WHERE deleted_at IS NULL` (BR-012, BR-013). Same idea: deleted rows stay for history
  but do not block a new slot at the same time.
- ADR-0002 — editable form and versioned summaries (uses the same idea: let the database enforce the rule)
