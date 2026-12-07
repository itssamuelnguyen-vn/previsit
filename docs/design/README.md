# PreVisit — UI design

| | |
|---|---|
| **Status** | **Direction A · Jade chosen on 2026-12-07.** The UI foundation PR builds it; new screens follow the mock. |
| **Date** | 2026-12-07 |
| **Mock** | [`index.html`](index.html) — one self-contained page, open it in a browser |
| **Related** | `CONVENTION.md` 3.4 (views), BR-070 (EN and VI), ADR-0004, ADR-0005 |

## How to view

- From Windows: open `\\wsl$\Ubuntu-24.04\home\samuelcruz\projects\previsit\docs\design\index.html` in a browser.
- From WSL: `explorer.exe docs/design/index.html`.
- The bar at the top switches **theme** (auto, light, dark) and **size** (desktop, phone). The phone size is a real
  layout change (container queries), not a zoom. On a phone, open the ☰ menu.

## Direction: A · Jade

| | |
|---|---|
| Feeling | Calm, rounded, airy |
| Primary | Jade `#0a7c66` (clinic scrubs); dark theme `#3cc9a6` |
| Fields | Mint `#dff3ec` |
| Urgent | Coral `#d93a2b`, only for errors and red flags |
| Type | **Be Vietnam Pro** 400/500/600/700, made for Vietnamese diacritics. **Self-hosted in the app** (`app/assets/fonts`, SIL Open Font License); only this mock loads it from Google Fonts |
| Corners | 14px cards, 10px controls |

Direction B · Cobalt (Lexend and Inter, square corners, cobalt `#2440d6`) was considered and not chosen.
Status colours: green = done, amber = needs attention (late, form needed, stale), urgent red = errors and red flags only.

## Decisions from the review (2026-12-07)

1. Doctor schedule on a phone: the "Add a slot" box goes **below** the slot list. Layouts use classes, never an inline
   `grid-template-columns`, so responsive rules can work.
2. The ☰ menu on a phone holds the navigation links, the language link and Sign out (or Sign in / Create account).
3. The doctor's page shows the **patient's email**: `users` has no name column, and the data model does not change.
   A patient name is in the PRD "Later" list (never sent to the LLM).
4. Doctor names match the seeds: "Dr. Lan Pham (demo)".
5. v0.1 creates **one slot at a time**. Creating many slots at once is in the PRD "Later" list.
6. Home title: "Your doctor knows why you're coming, before you walk in." — Vietnamese:
   "Bác sĩ đã biết vì sao bạn đến, trước khi bạn bước vào phòng khám."
7. Be Vietnam Pro is self-hosted, not loaded from Google Fonts.

## Screens in the mock

| Screen | States shown | Rules |
|---|---|---|
| Home (signed out) | Hero with a sample appointment card, 3 steps | PRD summary |
| Sign in | Error flash; **EN and VI side by side** | BR-008 |
| Sign up, check email | Field error under the field; the same page for any email | BR-006, BR-007 |
| Doctor schedule | Week grid (free, booked, past, empty), add one slot, overlap error, empty week; **day list on a phone, form below it** | BR-010 to BR-013 |
| Choose a doctor and book | Doctor list, day, free times, "just booked by someone else" flash, no free times | BR-020, BR-021, BR-022 |
| My appointments | Form needed / sent, cancelled, success flash, empty list | BR-024, BR-042 |
| Intake form | Red-flag "call 115" message, late notice; **EN and VI side by side** | BR-041 to BR-043, BR-054 |
| Doctor: pre-visit summary | Patient's answers beside the summary; pending, ready, stale, failed + Retry, no form yet; urgent mark; "AI-generated" label | BR-051 to BR-059 |
| Errors and notices | Success, info, warning, error flashes; 404 page | BR-071 |

Header variants: signed out (language, sign in, create account), patient (Book a visit, My appointments),
doctor (Schedule, Today). On a phone everything moves into the ☰ menu, Sign out included. Every page has the footer line "fake data, the AI summary never gives a diagnosis".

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

## Rules for building it

1. Tokens (colours, radius, fonts) become Tailwind v4 `@theme` variables in `app/assets/tailwind/application.css`;
   light and dark come from the same variables.
2. Repeated pieces become shared classes or partials: buttons (`btn`, primary, secondary, danger, small), inputs and
   field errors, card, flash (one partial in the layout), badge, empty state, date block, page header.
   One-off layout stays as Tailwind utilities in the view.
3. Accessibility: labels above fields, visible focus ring, 44px targets, error text linked to its field
   (`aria-invalid`, `aria-describedby`), flash with `role="alert"` for errors and `role="status"` otherwise,
   colour is never the only signal (badges have words).
4. Long Vietnamese text must fit: check every new screen in VI at phone width.

## Not built yet (PRD "Later")

Shown or implied in the mock but **coded later**: dark mode, illustrations, motion beyond the loading shimmer.
The UI foundation PR builds light mode only, with the tokens ready for dark mode.

## Open questions

- Language of the AI summary itself (PRD open question; the mock shows English).
