# ADR-0003: Store enums as strings with a check constraint

- Status: Accepted
- Date: 2026-12-07

## Context

Several columns hold one value from a short, fixed list:

| Column | Values | Check constraint | Rule |
|---|---|---|---|
| `users.role` | `patient`, `doctor` | `users_role_check` | BR-001 |
| `appointments.status` | `booked`, `cancelled` | `appointments_status_check` | BR-024 |
| `visit_summaries.status` | `pending`, `ready`, `failed`, `skipped` | `visit_summaries_status_check` | BR-051 |

Rails `enum` stores **integers** by default (`0`, `1`, …). We need to choose how to store these values
and how to stop bad values from getting into the database.

## Decision

Use a **string column**, a Rails `enum` with string values, and a PostgreSQL **check constraint**.

Migration:

```ruby
add_column :appointments, :status, :string, null: false, default: "booked"
add_check_constraint :appointments, "status IN ('booked', 'cancelled')",
                     name: "appointments_status_check"
```

Model:

```ruby
class Appointment < ApplicationRecord
  enum :status, { booked: "booked", cancelled: "cancelled" }, validate: true
end
```

- `validate: true` makes a wrong value a normal validation error (`valid?` is false),
  instead of an `ArgumentError` when the value is assigned. So a form can show a friendly message.
- Each constraint has an explicit name, `<table>_<column>_check`, the same names as in
  `docs/architecture/data-model.md`. Without `name:`, Rails generates a name like `chk_rails_1a2b3c4d5e`,
  which is hard to read in an error message.
- The check constraint stops a wrong value that skips the model:
  `update_column`, `insert_all`, raw SQL, or a typo in a migration.

## Alternatives considered

- **Integer enum (the Rails default).** Rejected.
  - In `psql`, logs and SQL queries you see `status = 1`, and you must remember what `1` means.
  - If someone changes the order of the array, `enum :status, [:booked, :cancelled]`,
    the old rows silently get a different meaning.
- **PostgreSQL enum type** (`create_enum`). Rejected for now.
  It is strict and small, but changing it is harder: you can add or rename a value, but removing one
  means creating a new type and moving the column. A check constraint is changed with one migration.
- **Lookup table** (`appointment_statuses` with a foreign key). Rejected. Too heavy for 2–4 fixed values that
  never change at runtime.
- **Model validation only, no constraint.** Rejected. Any code path that skips validations can save a wrong value.

## Consequences

### Positive

- Values are readable everywhere: console, `psql`, logs, CI failures, SQL in interviews.
- The database rejects wrong values, whatever code writes them.
- Reordering values in Ruby cannot change the meaning of old data.

### Negative

- Strings take a bit more space than integers. Not important at this size.
- To add a value we must change **three places together**: the `enum` in the model, the check constraint
  (a new migration that drops and adds it), and the tests. If we forget the constraint, saving fails in production.
  ADR-0001 has the same warning for the partial unique index.

## Related

- `docs/architecture/data-model.md`: conventions and the check constraint of each table
- ADR-0001: same idea, let the database enforce the rule
