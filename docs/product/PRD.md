# PreVisit — Product Requirements Document (PRD)

| | |
|---|---|
| **Version** | 0.1 (draft) |
| **Date** | 2026-11-15 |
| **Owner** | [Your Name] |
| **Status** | Draft — under review |

---

## 1. Summary

PreVisit is a web app for a small clinic. A patient books an appointment with a doctor and fills in a short symptom form before the visit. An AI model turns the form into a short **pre-visit summary** for the doctor. The doctor reads the summary before the visit and starts the visit already knowing the main problem.

PreVisit **does not diagnose** and **does not give medical advice**. It only organizes what the patient wrote.

> This is a portfolio project. It uses **fake data only**.

## 2. Problem

- Doctors often spend the first 5–10 minutes of a visit asking basic questions: what is the problem, when did it start, what medicine the patient takes.
- Patients forget important details when they are in front of the doctor.
- Paper forms in the waiting room are slow, and the doctor reads them only at the start of the visit.

## 3. Users

| User | Description | Main need |
|---|---|---|
| **Patient** | A person who wants to see a doctor at the clinic | Book a visit easily and tell the doctor about the problem before the visit |
| **Doctor** | A doctor who works at the clinic | Know the patient's main problem before the visit starts |

There is **no clinic admin** in v1.0. Doctor accounts are created by a seed script.

## 4. Goals and non-goals

**Goals (v1.0)**

1. A patient can book a free 30-minute slot without double booking.
2. A patient can submit a symptom form for each appointment.
3. A doctor can read an AI-generated summary of the form before the visit.
4. Each user can see only the data they are allowed to see.

**Non-goals (v1.0)**

- Diagnosis, treatment advice, or any medical decision by AI.
- Chat with AI.
- Payments, insurance, video calls.
- Real patient data.

## 5. Scope (v1.0 features)

| ID | Feature | Short description |
|---|---|---|
| F-01 | Accounts and roles | Patient sign up, log in, log out. Two roles: patient and doctor. |
| F-02 | Doctor availability | A doctor creates 30-minute time slots and deletes slots that are not booked. |
| F-03 | Booking | A patient sees free slots, books one, and can cancel under the cancellation rule. |
| F-04 | Intake form | After booking, a patient fills in a symptom form for that appointment. |
| F-05 | AI pre-visit summary | A background job sends the form to an LLM and saves a short summary. |
| F-06 | Doctor schedule | A doctor sees upcoming appointments and opens each summary. |
| F-07 | English and Vietnamese | Every page and email is available in English and Vietnamese. The language is in the URL (`/en`, `/vi`) and can be switched on every page (ADR-0004). |
| F-08 | Search engines and sharing | The public pages have their own title, description and a basic share card; every other page is hidden from search engines. Built with the deploy (v1.0), trimmed on 2026-12-11. |

The exact rules for each feature are in [`business-rules.md`](../business-rules.md).

## 6. User stories and acceptance criteria

### F-01 Accounts and roles

**US-01** As a patient, I want to create an account, so that I can book appointments.

- Given I am not logged in, when I sign up with a valid email and password, then I see "check your email" and receive a confirmation link. After I confirm, I can sign in as a patient. (BR-002, BR-007)
- The sign-up page never tells me whether an email already has an account. (BR-007)
- A user cannot choose the doctor role when signing up. (BR-002)

**US-02** As a user, I want to log in and log out, so that my data is safe.

- Every password field (sign in, sign up, new password) has a button to show or hide what I typed, so I can check it
  before I send it. Its label stays "Show password" / "Hiện mật khẩu" ("Show password confirmation" / "Hiện mật khẩu
  nhập lại" on the field that repeats it); screen readers hear whether it is pressed.
  Without JavaScript the button is not shown. (v1.0 M10, owner, 2026-12-13)
- As a patient, the header does not print my full email: a circle with my first letter and a short name open a menu
  with my full email and Sign out, on a computer and in the phone menu. A screen reader hears the full email. The
  menu closes on Esc and on a click outside it. The doctor's header does not change. (v1.0 M11, owner, 2026-12-13)

**US-12** As a patient, I want an Account page where I set a display name, so that the header shows the name I
choose. (v1.0 M12, **moved from "Later" (v1.1) into v1.0 by the owner on 2026-12-13**)

- Given I am a signed-in patient, when I open "Account" from the account menu, then I see my email (read-only), a
  "Display name" field, Save, and the notice that demo data, my account too, is deleted every night. (BR-064, BR-065)
- When I save a name, I see "Your display name is saved." and the header shows that name and its first letter. A
  Vietnamese name keeps its accents. An empty name goes back to the part of my email before "@". (BR-065)
- A name over 40 characters, or with a line break or an invisible character, is refused with the reason next to the
  field, and nothing is saved. (BR-065)
- My doctor still sees my email, never my display name. The name is never sent to the AI. (BR-055, BR-065)
- A doctor who opens the page gets "not found"; a visitor who is not signed in is asked to sign in first. (BR-065)
- The shared demo patients ("Try as a patient") already have a name; their field is locked with a sentence that
  says why, and the server refuses a change. (BR-065)

### F-02 Doctor availability

**US-03** As a doctor, I want to create time slots, so that patients can book them.

- Each slot is 30 minutes and starts at :00 or :30. (BR-010)
- I cannot create a slot in the past or more than 30 days ahead. (BR-011)
- I cannot create slots that overlap. (BR-012)

**US-04** As a doctor, I want to delete a slot that nobody booked, so that I can change my schedule.

- I cannot delete a booked slot. (BR-013)

### F-03 Booking

**US-05** As a patient, I want to see free slots for a doctor, so that I can choose a time.

**US-06** As a patient, I want to book a slot, so that I have an appointment.

- If two patients book the same slot at the same time, only one succeeds. The other sees a clear message. (BR-020)
- I cannot book a slot that starts in less than 1 hour. (BR-021)

**US-07** As a patient, I want to cancel my appointment, so that the slot is free for others.

- I can cancel only if the visit starts in 2 hours or more. (BR-030)
- After I cancel, the slot is free again. (BR-031)

**US-08** As a patient, I want to see my appointments, so that I remember my visits.

### F-04 Intake form

**US-09** As a patient, I want to describe my symptoms before the visit, so that the doctor understands my problem.

- I should send the form at least 1 hour before the visit. If I send it later, the form is still accepted but marked as late. (BR-042)
- I send the form once, until 10 minutes before the visit starts. After that it can no longer be sent, and a sent form cannot be edited. (BR-043; editing is in "Later", ADR-0002 Deferred)
- If my form mentions emergency signs, I see a message to call 115 right away. (BR-054)
- The form reminds me that this is a demo and that I must not enter real health information. (BR-062)

### F-05 AI pre-visit summary

**US-10** As a doctor, I want a short summary of the patient's form, so that I can prepare for the visit quickly.

- The summary only restates what the patient wrote. It has no diagnosis and no treatment advice. (BR-053)
- The summary is labeled "AI-generated — please confirm with the patient." (BR-056)
- The summary is written in the language the patient used to send the form; the labels around it follow my UI language. (BR-073)
- If the summary fails, I can see the failed status and the original form. (BR-051, BR-052)

### F-06 Doctor schedule

**US-11** As a doctor, I want to see my upcoming appointments with the summary status, so that I know which patients are ready.

### F-08 Search engines and sharing (v1.0, with the deploy)

Decided on 2026-12-08, so the work needs no new questions. **Trimmed by the owner on 2026-12-11** for the v1.0
date: v1.0 builds the allowlist, the title and description, `APP_URL` with `config.hosts`, and basic Open Graph tags
(`og:title`, `og:description`, `og:url`, `og:type`, `og:site_name`, `og:locale`) with `public/icon.png` as the image.
The canonical link, the `hreflang` links and the designed `og:image` are in "Later" (section 11).

**Built in v1.0 M8 (2026-12-13):** `SearchIndexing::ALLOWLIST` (`home#index`, `sessions#new`, `registrations#new`)
in `app/models/search_indexing.rb`, the tags in `app/views/layouts/_search_and_sharing.html.slim`, the texts under
`seo` in the locale files, and `config.x.app_url` for the absolute URLs. Sharing the link while the free host sleeps:
`docs/release.md`, "Before sharing a link".

- **Allowlist.** Only the home page, sign in and sign up may be indexed. Every other page has
  `<meta name="robots" content="noindex">` by default: pages that need sign in, forgot password, check your email,
  and pages with a token (password reset, email confirmation). `robots.txt` does not `Disallow` them, so a crawler
  can still read the `noindex`.
- **On the three indexed pages, in each locale:** their own `<title>` and meta description; a canonical link to the
  page itself in that locale, without the query string; `hreflang` links for `en`, `vi` and `x-default`, where
  `x-default` points to `/` (the root picks the language from the browser, ADR-0004); Open Graph `og:title`,
  `og:description`, `og:url`, `og:type` (`website`), `og:site_name`, `og:locale` (`en_US` / `vi_VN`) with
  `og:locale:alternate`, and `og:image`.
- **One base URL.** Absolute URLs (canonical, `hreflang`, `og:url`) and mailer links all come from one environment
  variable, `APP_URL`, never from `request.base_url`. Production turns on `config.hosts`, so a request with another
  Host header is rejected.
- **`og:image`:** a 1200×630 image designed for PreVisit, in the same style as the owner's LinkedIn cover image.
  Until it exists, `public/icon.png`.

## 7. AI behavior and safety

- The AI **summarizes only**. It must not diagnose, guess a disease, or suggest medicine.
- The emergency check is a **simple keyword rule in code**, not an AI decision. It works even when the AI service is down. (BR-054)
- We send **only the symptom form** to the LLM. No name, email, phone, or date of birth. (BR-055)
- The demo uses a **free LLM tier**. Free tiers may use the data to improve their products, so the app uses fake data only. (BR-060)
- A real product would need a paid plan with a data processing agreement and a medical review of the prompt.

## 8. Success metrics (for the demo)

| Metric | Target |
|---|---|
| Double bookings in tests (including two requests at the same time) | 0 |
| Summaries that are ready within 2 minutes after the form is submitted | ≥ 90% |
| Summaries with a diagnosis or treatment advice (checked on 10 sample forms) | 0 |
| Users who can see another user's data (checked by policy tests) | 0 |

## 9. Assumptions and constraints

- One clinic, one time zone: **Asia/Ho_Chi_Minh**. Times are stored in UTC.
- The user interface is in English.
- The free LLM tier has daily limits, so the app must handle rate-limit errors (HTTP 429, `RESOURCE_EXHAUSTED` on
  Gemini), through the normal retry path (BR-052).
- The demo uses the **Gemini free tier**, which may use what is sent to improve Google's products. The intake form
  therefore warns the patient not to enter real health information (BR-062), on top of "fake data only" (BR-060).
- Specs and CI never call the real LLM: the call is stubbed in specs, and CI needs no API key.
- Built by one developer in about 4 weeks next to a job search.

## 10. Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| AI writes a diagnosis or advice | Patient safety, trust | Strict prompt, doctor-only summary, label "AI-generated", test with 10 sample forms |
| Free LLM tier limit is reached | Summary not created | Retry with backoff, `failed` status, doctor can retry, original form is always visible |
| The free LLM tier may use the form content | Real health data could leave the app | Fake data only (BR-060), a notice on the form (BR-062); a paid tier before any real use (section 11) |
| Two patients book the same slot | Broken schedule | Unique constraint in the database, not only a check in Ruby |
| Users see other users' data | Privacy problem | Pundit policies and policy tests for every action |
| Project scope grows | Not finished on time | Anything new goes to "Later" (section 11) |

## 11. Later (out of scope for v1.0)

- Chat with AI instead of a form
- Email or SMS reminders
- Clinic admin role, doctor accounts managed in the UI
- Doctor cancels or moves an appointment
- Encryption of single database fields, full audit log
- Several LLM providers with automatic fallback, local model (Ollama)
- Mobile app and public API
- Several intake question sets (`form_version` column on `intake_forms`, default 1)
- Edit the intake form after sending it, with one summary per form version, "skipped" and "stale" summaries (BR-044, BR-058, BR-059; ADR-0002, deferred on 2026-12-10 to keep the v0.2 date; the ADR says how to add it back)
- Slots with variable length (needs a PostgreSQL exclusion constraint on `availability_slots` instead of the partial unique index on `[doctor_id, starts_at]`)
- Delete accounts that are not confirmed after a number of days
- A separate "send the confirmation link again" page (today: sign in with the correct password)
- Patient name shown to the doctor (a `users` column; never sent to the LLM, BR-055)
- Clinic working hours as a server rule: limit the times a slot can be opened, per doctor and per weekday (v0.2 has a
  fixed 07:00–17:00 axis with a lunch band on the Schedule page, UI only; a slot can still start at any :00 or :30).
  Needs a new business rule
- Schedule page: keep the keyboard focus on the cell's button for the whole request. Today Turbo disables the button
  while it is sent (`data-turbo-submits-with`), so the focus is on `<body>` until the Turbo Stream comes back, and a
  Tab pressed in that moment starts again at the top of the page. Option: `aria-disabled="true"` plus a "busy"
  guard instead of `disabled`, so the button keeps the focus (advisor's note on PR #54)
- Schedule page: fixed weekly hours that open themselves, "copy last week", and opening a whole morning or day in one
  click (needs an endpoint that opens many slots in one request)
- UI: dark mode (tokens are ready in `docs/design/`), illustrations, motion beyond loading states
- Remove Active Storage completely if the app still has no upload feature (today only `variant_processor = :disabled` is set)
- Session expiry: sign out after a period of inactivity (idle timeout), and a session cookie that is not `permanent` (the Rails 8 authentication generator uses a permanent cookie and sessions never expire: `cookies.signed.permanent[:session_id]` in `app/controllers/concerns/authentication.rb`; advisor's site review, 2026-12-10)
- One date format across the app (today a few pages spell dates differently)
- The AI summary in the doctor's language, not the language of the form (today BR-073)
- Live updates of the doctor's appointment page when a summary is ready (Turbo Streams broadcast from the job, which
  needs Action Cable with Redis in production); v0.2 has a "Check again" link instead
- Booking page: a strip of the 7 days from today, instead of the Monday-to-Sunday calendar week (today the strip uses
  `ScheduleWeek`, shared with the doctor's Schedule page, so early in the week it shows past days greyed out)
- Privacy (advisor's site review, 2026-12-10; needed before any real data, under Vietnam's 2025 Law on Personal Data
  Protection): a full privacy notice (v1.0 has a short page, 2026-12-11), and the patient's consent before the intake form is sent (health data is sensitive
  personal data). The page must name the cookies: the sign-in cookie, and the Rails session cookie every visitor gets
  on the first page to keep the Content-Security-Policy nonce (BR-063: essential, no personal data, no tracking)
- Account page (v1.0 has the display name, M12): change the email, change the password, delete the account (BR-024
  keeps appointments for history, so deleting needs a rule first)
- An email that reminds the patient to fill in the form before the deadline (BR-043)
- Intake form: a fixed line "In an emergency, call 115" on every form, not only when a red flag is found (BR-054)
- Small links: make every link and button at least 24×24 px (WCAG 2.2 target size), for example the language switch
  and the footer links
- Automated accessibility checks in CI (`axe-core-rspec` on the main pages)
- Drop `X-Forwarded-For` from a request whose `REMOTE_ADDR` is not a trusted proxy (a middleware before
  `ActionDispatch::RemoteIp`; Rails believes the header from anyone). Not needed on Render, where every request
  crosses Cloudflare (ADR-0008). Do it when the `ForwardedForWarning` line appears in the log, or before moving to
  another host (Hetzner)
- A sign-in rate limit per email address, on top of the one per IP. Left out on purpose (owner, 2026-12-12): anyone
  could then lock another person out by typing wrong passwords for their address
- Validate `render.yaml` in CI. `render blueprints validate` (Render CLI) authenticates with a token, so CI would need
  a `RENDER_API_KEY` secret; the offline JSON schema (`https://render.com/schema/render.yaml.json`) checks only the
  structure and would not have caught a plan rule such as "max shutdown delay is not supported for free tier
  services" (the first Blueprint's error, 2026-12-12: the file with that error passes the schema, checked by hand).
  Not done in v1.0: no secret in CI for this
- Booking page: a screen reader does not announce the "less than 2 hours away, cannot be cancelled online" notice
  (BR-030) when the "booking" Turbo Frame shows the chosen time. The Confirm button already points to it with
  `aria-describedby` (read when the button gets focus); what is missing is a live region (`role="status"`) so it is
  read as soon as the frame changes (advisor's check of PR #56, 2026-12-11)
- Schedule page in Firefox and with a real screen reader (NVDA, VoiceOver): one-click open and close, keyboard focus,
  the `role="status"` line. Checked only in Chromium on PR #54 (keyboard driven over the DevTools protocol, and by
  the advisor). Moved here by the owner on 2026-12-11 as a **known limitation of v0.2.0**
- Check "sign out, then Back" in Firefox: the page with health data must not come back (checked in Chromium only on
  PR #56; `no-store` and Turbo `no-cache` are sent, cache-clearing JavaScript only if Firefox fails)
- From the advisor's release check of v0.2 (2026-12-11), none of them blocks the release:
  - The language switch keeps the page's URL parameters (today `/en/book?doctor=…&day=…` switches to `/vi/book` with
    the doctor and the day lost)
  - Return after sign in by role: a page stored before sign in that the signed-in role cannot open (a doctor page
    for a patient, or the other way) should lead to the role's start page, not to an error
  - The static 400 page in both languages like 404, 422 and 500 (the 406 page was removed with `allow_browser`, 2026-12-12), and the right `lang` on every error page
  - The development error page, when Turbo shows it inside the current page (a Turbo visit or form that gets an
    error, Turbo's ErrorRenderer), keeps that page's CSP, which blocks its `onclick` buttons; opened directly it
    works. Development only. (The production error pages' inline styles are allowed by hash since the v0.2 release
    polish.)
  - Booking page: mark the times that overlap an appointment the patient already has (BR-023), before Confirm
    instead of after it
  - Schedule page in "Open and close times": say why a week more than 30 days ahead cannot be opened (BR-011)
  - Mailer previews (`ActionMailer::Preview`) for the bilingual emails (BR-072), so their wording can be read in
    the browser
- `request_authentication` stores only GET URLs to return to after sign in (moved here from the v1.0 Nice list by
  the owner, 2026-12-13, with the other Nice items already in this list)
- The running commit on `/up` (or a header), from Render's `RENDER_GIT_COMMIT`, to see which commit production runs
  without guessing from behavior (owner, 2026-12-13)
- The sender's logo in Gmail (BIMI): needs DMARC at `quarantine` or `reject` (today `p=none`) and a paid VMC or CMC
  certificate (owner, 2026-12-13)
- The phone menu closes on Esc and on a click outside it, like the account menu of M11 (owner's choice for M11,
  2026-12-13: `<details>` with a small Stimulus controller)
- A faster nightly reset: the first run took 108.8 s on production (1.6 s on CI), because every seed insert crosses
  from GitHub's runner to Neon in Singapore while the TRUNCATE lock holds the tables. Insert the demo slots with
  `insert_all` (one statement), or run the reset closer to the database
- F-08 parts cut on 2026-12-11: a canonical link per page and locale, `hreflang` links for `en`, `vi` and
  `x-default` (to `/`), and a 1200×630 `og:image` designed for PreVisit (`public/icon.png` until then)
- Mount `/sidekiq` (Sidekiq::Web) again for staff. Not on the public demo: "Try as a doctor" makes any visitor a
  doctor, so a "doctors only" check would open the dashboard to everyone
- A paid host when the free tier is not enough (the web service sleeps after 15 minutes, Key Value Free keeps no
  data across a restart): Render paid, or Hetzner + Kamal 2 with `config/deploy.yml` (ADR-0008)
- **Before any real use (real patients): move the LLM to a paid tier.** The free tier may use what is sent to
  improve the provider's products; check the provider's data terms first. Until then the app is a demo with fake
  data only (BR-060, BR-062)

## 12. Open questions

- [ ] Default values marked "(default)" in `business-rules.md` need to be confirmed.
- [x] Language of the AI pre-visit summary (v0.2): decided on 2026-12-10, the language the patient used to send the form (BR-073).

## 13. Glossary

| Term | Meaning |
|---|---|
| **Slot** | A 30-minute time when a doctor is free to see a patient |
| **Appointment** | A slot booked by a patient |
| **Intake form** | The symptom form a patient fills in before the visit |
| **Pre-visit summary** | The short AI-generated text for the doctor, made from the intake form |
| **Red flag** | A symptom that may mean an emergency, for example chest pain |
