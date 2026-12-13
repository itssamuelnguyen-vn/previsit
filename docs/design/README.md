# PreVisit — UI design

| | |
|---|---|
| **Status** | **Direction A · Jade chosen on 2026-12-07.** The UI foundation PR builds it; new screens follow the mock. |
| **Date** | 2026-12-07 |
| **Mock** | [`index.html`](index.html) — one self-contained page, open it in a browser |
| **Related** | `CONVENTION.md` 3.4 (views), BR-070 (EN and VI), ADR-0004, ADR-0005 |

## How to view

- From Windows: open `docs\design\index.html` through the WSL share (`\\wsl$\<distro>\home\<user>\...`) in a browser.
- From WSL: `explorer.exe docs/design/index.html`.
- The bar at the top switches **theme** (auto, light, dark) and **size** (desktop, phone). The phone size is a real
  layout change (container queries), not a zoom. On a phone, open the ☰ menu.

## Direction: A · Jade

| | |
|---|---|
| Feeling | Calm, rounded, airy |
| Primary | Jade `#0a7c66` (clinic scrubs); dark theme `#3cc9a6` |
| Fields | Mint `#dff3ec` |
| Urgent | Red `#b42318` on white or on `#fde8e5`, only for errors and red flags: one token for text, dots, borders and badges. It passes WCAG AA for text (5.59:1 on `#fde8e5`); the first red `#d93a2b` gave only 3.89:1 there (advisor, 2026-12-10) |
| Type | **Be Vietnam Pro** 400/500/600/700, made for Vietnamese diacritics. **Self-hosted in the app** (`app/assets/fonts`, SIL Open Font License); only this mock loads it from Google Fonts |
| Corners | 14px cards, 10px controls |

Direction B · Cobalt (Lexend and Inter, square corners, cobalt `#2440d6`) was considered and not chosen.
Status colours: green = done, amber = needs attention (late, form needed, stale), urgent red = errors and red flags only.

## Decisions from the review (2026-12-07)

1. Layouts use classes, never an inline `grid-template-columns`, so responsive rules can work. (The first decision
   here, the "Add a slot" box below the list on a phone, ended with PR C: see "Doctor schedule (v0.2, PR C)".)
2. The ☰ menu on a phone holds the navigation links, the language link and Sign out (or Sign in / Sign up).
3. The doctor's page shows the **patient's email**: `users` has no name column, and the data model does not change.
   A patient name is in the PRD "Later" list (never sent to the LLM).
4. Doctor names match the seeds. `display_name` has **no title** ("Lan Pham (demo)"); views add it from the locale
   with `doctor_name` ("Dr. Lan Pham (demo)", "BS. Lan Pham (demo)"), in the header and everywhere a doctor's name
   is shown.
5. v0.1 creates **one slot at a time**. Since PR C (v0.2) that is one click on a cell; opening many at once is in the
   PRD "Later" list.
6. Home title: "Your doctor knows why you're coming, before you walk in." — Vietnamese:
   "Bác sĩ đã biết vì sao bạn đến, trước khi bạn bước vào phòng khám."
7. Be Vietnam Pro is self-hosted, not loaded from Google Fonts.

## Doctor schedule (v0.2, PR C)

The owner's plan of 2026-12-10, with the advisor's rules of 2026-12-11. It replaces the mock's Schedule screen.

- **Time axis:** rows every 30 minutes from 07:00 to 16:30, a "Lunch break 12:00–13:30" band, then a row for any
  other time that has a slot that week (no slot is ever hidden). The hours are UI only (`ClinicHours`), not a rule.
- **Two modes**, plain links in the URL: "View" (default: booked times open their appointment page) and "Open and
  close times" (`?mode=edit`: an empty future cell, dashed with "+", opens the time; a "Free" cell closes it; booked
  and past cells are not clickable). No confirm dialog: the mode is the safeguard.
- **A cell keeps one id** in every state (`slot-2026-12-14-0900`, and `phone-slot-...` in the phone list), and its
  button one id (`...-button`), so the Turbo Stream that morphs it keeps the keyboard focus.
- **Feedback:** a `role="status"` line under the modes says what happened, success and refusal alike ("Opened 09:00,
  Mon 14 Dec."). A button shows "…" and is disabled while it is sent (`data-turbo-submits-with`).
- **Booked cell:** the patient's email up to "@", the summary state; the whole email in the title and the
  aria-label; possible urgent symptoms (BR-054): a red border and a "! Urgent" badge.
- **Phone:** a 7-day strip (`?day=`; default today in the current week, else Monday), then the chosen day: its slots
  in "View", every time with "Open" or "Close" (44px) in edit mode.

## Screens in the mock

| Screen | States shown | Rules |
|---|---|---|
| Home (signed out) | Hero with a sample appointment card, 3 steps | PRD summary |
| Sign in | Error flash; **EN and VI side by side** | BR-008 |
| Sign up, check email | Field error under the field; the same page for any email | BR-006, BR-007 |
| Doctor schedule | Week grid (free, booked, past, empty), add one slot, overlap error, empty week; **day list on a phone, form below it**. Replaced in v0.2 by "Doctor schedule (v0.2, PR C)" below | BR-010 to BR-013 |
| Choose a doctor and book | Doctor list, day, free times, "just booked by someone else" flash, no free times | BR-020, BR-021, BR-022 |
| My appointments | Form needed / sent, cancelled, success flash, empty list | BR-024, BR-042 |
| Intake form | Red-flag "call 115" message, late notice; **EN and VI side by side** | BR-041 to BR-043, BR-054 |
| Doctor: pre-visit summary | Patient's answers beside the summary; pending, ready, stale, failed + Retry, no form yet; urgent mark; "AI-generated" label | BR-051 to BR-059 |
| Errors and notices | Success, info, warning, error flashes; 404 page | BR-071 |

Header variants: signed out (language, sign in, sign up), patient (Book a visit, My appointments,
and the account menu: a circle with the first letter and the part of the email before "@", which opens a card with
the full email and Sign out; M11), doctor (Schedule, Today, the doctor's name). On a phone everything moves into the ☰
menu, Sign out included; for a patient, an account block with the same letter, short name and full email. Every page has the footer line "fake data, the AI summary never gives a diagnosis".

## What is built (UI foundation, 2026-12-07)

| Piece | Where |
|---|---|
| Tokens (`ink`, `muted`, `line`, `surface`, `sunk`, `pri`, `soft`, `soft-ink`, `urgent`, `warn`, `ok`, `rounded-card`, `rounded-control`) | `@theme` in `app/assets/tailwind/application.css`, usable as utilities: `bg-pri`, `text-muted`, `border-line`, … |
| Shared classes: `btn` (+ `btn-primary`, `btn-secondary`, `btn-danger`, `btn-sm`), `card`, `label`, `input`, `hint`, `field-error`, `flash` (+ `-notice`, `-alert`, `-info`), `badge` (+ `-ok`, `-warn`, `-urgent`, `-info`), `empty-state`, `page-title`, `page-sub`, `skip-link` | `@layer components` in the same file |
| Font | `app/assets/fonts/` (Vietnamese and Latin subsets, 400–700, `OFL.txt`), `@font-face` in `app/assets/stylesheets/fonts.css` |
| Layout: skip link, header (desktop + phone menu), flash (once, `role="alert"` / `role="status"`), footer | `app/views/layouts/application.html.slim` and `_header`, `_language_switch`, `_logo`, `_flash`, `_footer` |
| Field errors linked to their input | `FormErrorsHelper#field_error_attributes`, `#field_error` |
| Restyled pages | home, sign in, sign up, check email, confirm email, forgot and reset password |

New screens (schedule, booking, appointments, intake form, summary) use these pieces and follow `index.html`.

## Voice and words

Every text in `config/locales/en.yml` and `vi.yml` follows these rules. A new page is checked against them in
Vietnamese first.

- Speak to the person as **"you" / "bạn"**. Short, polite sentences in a calm clinic voice: clear, never joking,
  never blaming.
- Write Vietnamese as a Vietnamese person would say it. **Do not translate word by word** from English.
- An error says **what to do**, not only what is wrong: "Vui lòng nhập email." rather than "Email không thể để trắng".
- A field error is **one full sentence written for that field**, in the locale at
  `activerecord.errors.models.<model>.attributes.<attribute>.<error>` (`blank`, `invalid`, `too_short`,
  `confirmation`, `password_too_long`, …). Under the field the view shows the **message**
  (`errors.messages_for`), never the full message: the label above already names the field. Only the first error
  of a field is shown.
- No placeholder that repeats the label. A rule the person must follow is a hint under the field; when the field has
  an error, the error replaces the hint.
- Never state a limit that is not what the code checks (bcrypt's limit is 72 **bytes**, so no "72 characters").
- Never reveal whether an email has an account (BR-007): say what was done ("we've sent an email"), the same for
  everyone.

**Terms** — use exactly these words:

| English | Vietnamese |
|---|---|
| sign in | đăng nhập |
| sign up | đăng ký |
| appointment, visit | lịch hẹn |
| intake form | phiếu khám |
| doctor | bác sĩ (before a name: "BS.") |
| patient | bệnh nhân |
| email | email (not "thư") |
| link | liên kết |
| time slot | khung giờ |

## Rules for building it

1. Tokens (colours, radius, fonts) become Tailwind v4 `@theme` variables in `app/assets/tailwind/application.css`;
   light and dark come from the same variables.
2. Repeated pieces become shared classes or partials: buttons (`btn`, primary, secondary, danger, small; any `btn`
   that is `disabled` turns grey with muted text and a not-allowed cursor, whatever its variant), inputs and
   field errors, card, flash (one partial in the layout), badge, empty state, date block, page header.
   One-off layout stays as Tailwind utilities in the view.
3. Flash: on a form page it sits inside the form column (`page-column`, via `render_flash_once`), right under the
   page title, so it lines up with the form; on other pages the layout shows it at the top of `main`.
4. Accessibility: labels above fields, visible focus ring, 44px targets, error text linked to its field
   (`aria-invalid`, `aria-describedby`), flash with `role="alert"` for errors and `role="status"` otherwise,
   colour is never the only signal (badges have words).
5. Long Vietnamese text must fit: check every new screen in VI at phone width.

## Not built yet (PRD "Later")

Shown or implied in the mock but **coded later**: dark mode, illustrations, motion beyond the loading shimmer.
The UI foundation PR builds light mode only, with the tokens ready for dark mode.

## Open questions

- Language of the AI summary itself (PRD open question; the mock shows English).
