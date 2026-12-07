# ADR-0005: Email confirmation, and sign up that does not reveal existing accounts

- Status: Accepted
- Date: 2026-12-07
- Amends: ADR-0004, point 7 (emails are now in both languages)

## Context

Since PR #24, sign up showed "Email address has already been taken" for an email that has an account, and a
new account was signed in at once. Anyone could test a list of emails and learn who has an account at the clinic
(account enumeration). For a clinic, "this person is a patient here" is private information.

Sign up must give the same result for a new and an existing email, and a new account must prove that its owner
reads that inbox.

## Decision

1. **`users.confirmed_at`** (nullable). An account with no `confirmed_at` cannot sign in. The migration marks every
   existing account as confirmed (`confirmed_at = created_at`).
2. **Confirmation token** with Rails' `generates_token_for` (the same mechanism Rails 8 uses for password reset):
   `generates_token_for :email_confirmation, expires_in: 24.hours { [email_address, confirmed_at] }`. The token is
   signed, so no token column is stored. Confirming changes `confirmed_at`, so a token works once.
3. **No uniqueness validation on `User#email_address`.** That validation was the leak ("has already been taken").
   The unique index on `users.email_address` still stops duplicates.
4. **Sign up** (`RegistrationsController#create`):
   - builds the user (this always runs bcrypt once) and checks format, password length and confirmation; errors are
     shown the same way for any email (422);
   - a new email: saves the user (patient, unconfirmed) and sends a confirmation email;
   - an existing email (or `RecordNotUnique` from a parallel sign up): saves nothing and sends a notice to that
     address, with links to sign in and to reset the password;
   - both: `303` redirect to the same "check your email" page.
5. **Confirmation**: the link opens a page with a "Confirm" button (`GET` shows, `PATCH` confirms). Mail scanners
   that open links must not confirm an account. After confirming, the user is sent to the sign-in page.
6. **Sign in** with an unconfirmed account: with the correct password, the confirmation email is sent again and the
   "check your email" page is shown; otherwise the usual sign-in error. Only someone who knows the password can see
   the difference.
7. **Password reset** proves that the user reads the inbox, so a successful reset also confirms the account.
8. **Rate limits** on sign up: 10 per 3 minutes per IP (as before) and 5 per hour per email address, so nobody can
   flood one inbox with notices.
9. **Emails contain Vietnamese first, then English**, in one message. Links keep the locale of the page where the
   action started.

## Timing

Both branches of sign up run bcrypt once (when the password is assigned), the same `SELECT` by email and one
`deliver_later`. Only the new-email branch runs an extra `INSERT` (about 1–3 ms). We accept this difference: it is
far smaller than network jitter, and the rate limits make many measurements slow. A spec checks that both branches
run bcrypt exactly once, so a later change cannot make one branch much faster.

## Alternatives considered

- **Keep "already taken", add CAPTCHA or rate limits only.** Rejected. Slows enumeration but still answers the
  question for every email tried.
- **Magic links (no password).** Rejected for v1.0. A bigger change to sign in, and the PRD asks for passwords.
- **Confirm on `GET`.** Rejected. Mail security scanners open links and would confirm accounts.
- **Sign in right after confirming.** Rejected. Whoever opens the link would be signed in without the password.
- **A token column.** Rejected. `generates_token_for` gives a signed, expiring, single-use token without storage.

## Consequences

### Positive

- Sign up, sign in and password reset no longer tell anyone whether an email has an account.
- Every account proves its email before use.

### Negative

- A new patient needs one more step (open the email) before the first sign in.
- Sign up depends on email delivery and on Sidekiq running (`deliver_later`).
- Unconfirmed accounts can pile up. A cleanup job is in the PRD "Later" list.
- About 1–3 ms of timing difference remains (see Timing).

## Related

- `docs/business-rules.md`: BR-002, BR-006, BR-007, BR-008, BR-072
- `docs/product/PRD.md`: US-01
- ADR-0004 (locales), ADR-0001 (database rules, rescue `RecordNotUnique`)
