# PreVisit — UI design

| | |
|---|---|
| **Status** | Draft for review. The owner chooses direction A or B; then the UI foundation PR builds it. |
| **Date** | 2026-12-07 |
| **Mock** | [`index.html`](index.html) — one self-contained page, open it in a browser |
| **Related** | `CONVENTION.md` 3.4 (views), BR-070 (EN and VI), ADR-0004, ADR-0005 |

## How to view

- From Windows: open `\\wsl$\Ubuntu-24.04\home\samuelcruz\projects\previsit\docs\design\index.html` in a browser.
- From WSL: `explorer.exe docs/design/index.html`.
- The bar at the top switches **direction** (A Jade / B Cobalt), **theme** (auto, light, dark) and **size** (desktop, phone).
  The phone size is a real layout change (container queries), not a zoom.

## The two directions

| | A · Jade | B · Cobalt |
|---|---|---|
| Feeling | Calm, rounded, airy | Crisp, denser, square |
| Primary | Jade `#0a7c66` (clinic scrubs) | Cobalt `#2440d6` (hospital sign) |
| Fields | Mint `#dff3ec` | Sky `#e6ebff` |
| Urgent | Coral `#d93a2b` | Rose `#c8174f` |
| Type | Be Vietnam Pro (made for Vietnamese diacritics) | Lexend headings, Inter text |
| Corners | 14px cards, 10px controls | 6px cards, 4px controls |

Both keep the same layout, components and states; only tokens change. Status colours are shared: green = done,
amber = needs attention (late, form needed, stale), urgent red = errors and red flags only.

## Screens in the mock

| Screen | States shown | Rules |
|---|---|---|
| Home (signed out) | Hero with a sample appointment card, 3 steps | PRD summary |
| Sign in | Error flash; **EN and VI side by side** | BR-008 |
| Sign up, check email | Field error under the field; the same page for any email | BR-006, BR-007 |
| Doctor schedule | Week grid (free, booked, past, empty), add-slots form, overlap error, empty week; **day list on a phone** | BR-010 to BR-013 |
| Choose a doctor and book | Doctor list, day, free times, "just booked by someone else" flash, no free times | BR-020, BR-021, BR-022 |
| My appointments | Form needed / sent, cancelled, success flash, empty list | BR-024, BR-042 |
| Intake form | Red-flag "call 115" message, late notice; **EN and VI side by side** | BR-041 to BR-043, BR-054 |
| Doctor: pre-visit summary | Patient's answers beside the summary; pending, ready, stale, failed + Retry, no form yet; urgent mark; "AI-generated" label | BR-051 to BR-059 |
| Errors and notices | Success, info, warning, error flashes; 404 page | BR-071 |

Header variants: signed out (language, sign in, create account), patient (Book a visit, My appointments),
doctor (Schedule, Today). Every page has the footer line "fake data, the AI summary never gives a diagnosis".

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

- Which direction, A or B?
- Language of the AI summary itself (PRD open question; the mock shows English).
