# PreVisit — Business Rules

| | |
|---|---|
| **Version** | 0.16 |
| **Date** | 2026-12-13 |
| **Related** | [PRD](product/PRD.md) |

Each rule has an ID (`BR-xxx`). Code, tests, pull requests and issues refer to these IDs.
Every rule must have at least one automated test.

---

## 1. Accounts and access

| ID | Rule |
|---|---|
| BR-001 | There are two roles: `patient` and `doctor`. Each user has exactly one role. |
| BR-002 | Patients sign up by themselves and must **confirm their email** before they can sign in. Doctor accounts are created only by the seed script in v1.0 (already confirmed). Nobody can choose the doctor role in the sign-up form. |
| BR-003 | A patient can see and change only their **own** appointments and intake forms. |
| BR-004 | A doctor can see only appointments booked **with them**, and the intake forms and summaries of those appointments. |
| BR-005 | Patients **cannot** see the AI summary. The summary is for doctors only. |
| BR-006 | Sign up needs a valid email address and a password of **at least 8 characters**, not **only spaces**, and not one of about 20 **common passwords** (`User::COMMON_PASSWORDS`, letter case ignored). A password reset follows the same rules and says which one failed. An email belongs to one account only (letter case does not matter); the database enforces this, and it is **never shown on screen** (BR-007). |
| BR-007 | Sign up shows the **same result** for a new and an existing email: same status, page and message ("check your email"). A new email gets a confirmation link, valid **24 hours** and usable once. An existing email gets a notice with links to sign in and to reset the password. At most **5 sign-up attempts per hour** for one email address. |
| BR-008 | An unconfirmed account cannot sign in. With the correct password, the confirmation email is sent again and the "check your email" page is shown; otherwise the usual sign-in error is shown. A successful password reset also confirms the email. |

## 2. Time slots

| ID | Rule |
|---|---|
| BR-010 | A slot is always **30 minutes**. It starts at minute :00 or :30. |
| BR-011 | A doctor can create slots only in the future and at most **30 days** ahead. |
| BR-012 | Slots of the same doctor cannot overlap. |
| BR-013 | A doctor can delete a slot only if it has no active appointment. A deleted slot stays in the database (soft delete), so its cancelled appointments keep their history. Patients cannot see or book a deleted slot, and the doctor can create a new slot at the same time. |
| BR-014 | All times are stored in UTC and shown in the clinic time zone `Asia/Ho_Chi_Minh`. |

## 3. Booking

| ID | Rule |
|---|---|
| BR-020 | A slot can have **at most one active appointment**. This is enforced by a unique constraint in the database, so it also works when two requests arrive at the same time. |
| BR-021 | A patient can book a slot only if it starts in **1 hour or more**. |
| BR-022 | A patient can have at most **3 upcoming active appointments** at the same time. |
| BR-023 | A patient cannot have two active appointments at the same time, even with different doctors. |
| BR-024 | Appointment status is `booked` or `cancelled`. Appointments are never deleted. They stay for history. |

## 4. Cancellation

| ID | Rule |
|---|---|
| BR-030 | A patient can cancel only if the visit starts in **2 hours or more**. If it is less than 2 hours, the app shows: "It is too late to cancel online. Please call the clinic: 028 0000 0000." The number is the clinic's (fake, BR-060), a `tel:` link on the page. Because BR-021 lets a patient book 1 hour ahead, a time **1 to 2 hours away** can be booked but never cancelled online: when such a time is chosen, the booking page says so before Confirm: "This visit is less than 2 hours away, so it cannot be cancelled online." |
| BR-031 | When an appointment is cancelled, its slot becomes free and other patients can book it. |
| BR-032 | A cancelled appointment cannot be booked again. The patient makes a new booking. |

## 5. Intake form

| ID | Rule |
|---|---|
| BR-040 | Each appointment has at most **one** intake form. |
| BR-041 | Form fields: **main symptom** (required, max 500 characters), **when it started** (required, one of: today, 1–3 days, 4–7 days, 1–4 weeks, over 1 month), **severity from 1 to 10** (required), **current medicines** (optional, max 500 characters), **allergies** (optional, max 500 characters), **in your own words** (optional, max 1,000 characters; stored as `other_notes`; on the form right after the severity). |
| BR-042 | The patient should send the form **at least 1 hour** before the visit. The form is **late** if it was sent less than 1 hour before the visit start. A late form is still accepted, and the doctor sees a "late" mark. "Late" is computed from the times, not stored. |
| BR-043 | The patient sends the form **once**, until **10 minutes before** the visit start. After that, the form cannot be sent. A sent form cannot be edited (BR-044 is deferred). |
| BR-044 | *Deferred on 2026-12-10 (ADR-0002 Deferred, PRD "Later").* Was: before the cutoff in BR-043 the patient can edit the form; each submit or edit creates a new form version and a new summary. |
| BR-045 | If an appointment is cancelled, its form can no longer be sent. |

## 6. AI pre-visit summary

| ID | Rule |
|---|---|
| BR-050 | Sending the form creates a `pending` summary, in the same database transaction as the form. A **background job** is enqueued after the transaction commits and writes the summary. The patient does not wait for the AI. |
| BR-051 | Summary status is `pending`, `ready` or `failed`. The doctor always sees the original form and the status of its summary. |
| BR-052 | If the LLM call fails (timeout, HTTP 429, which Gemini's free tier returns as `RESOURCE_EXHAUSTED` when its quota is used up, or 5xx), the job retries up to **3 times** with backoff: at most **4 calls** per summary in all (the LLM library's own retries are off), **counted in the database** (`visit_summaries.llm_calls`), so a job enqueued again after its waiting retry was lost cannot make more. After that the status is `failed` with an error code, and the doctor can press "Retry". A request the provider refuses, a missing or bad key, or an empty answer fails at once. Retry sets the **same** summary back to `pending`, clears the error code, starts a new count of at most 4 calls and enqueues the job again. It does not create a new summary. Retry is allowed for a `failed` summary, and for a summary still `pending` more than **10 minutes** after its last change (its job was probably lost: the queue was down, or a worker was killed), and only by the **doctor of the appointment**. When the job runner starts, every summary still `pending` more than **10 minutes** after its last change gets its job again by itself, with only the calls it has left; `ready` and `failed` summaries are never touched, and Retry stays. |
| BR-053 | The pre-visit summary has two parts. **1. A digest line, made by code, never by the AI:** the main symptom, when it started, severity, current medicines and allergies, joined with " · ", with labels in the form's language ("Sore throat · started: 1–3 days ago · severity: 3/10 · medicines: not given · allergies: penicillin"); an empty optional answer says "not given" / "chưa ghi", never left out. **2. AI points, only when the patient wrote in their own words:** 1 to 4 short points starting with "•", each restating one thing the patient said, never more points than the things they said. Each point is about the patient, in the **third person**, and starts with "The patient" / "Bệnh nhân", never "I" / "tôi", even when the patient wrote in the first person. With no story the summary is `ready` with no AI text and the LLM is not called. The AI part **must not** include a diagnosis, a possible disease, or treatment advice, and reads the patient's text as data, never as instructions. |
| BR-054 | **Red flags** are checked by a keyword rule in code, **not by AI**. Red flags: chest pain, trouble breathing, fainting, heavy bleeding. If the form mentions a red flag, the patient immediately sees "If this is an emergency, call 115 now", and the doctor sees a "Possible urgent symptoms" mark. The check runs when the form is sent, on the main symptom and the patient's own words (`other_notes`), in English and Vietnamese (with or without accents). The codes of the red flags that matched are saved on the form, so they show what the patient was warned about. Matching is by whole words: a word typed with accents must match the keyword with its accents ("ngạt" is not "ngất"), a word typed without any accent matches the keyword without accents ("dau nguc"). Known limits, accepted because a false alarm is safer than a missed one: negation is not understood ("Không đau ngực" is flagged), and a word typed without accents that can be a red flag is flagged ("ngat" can be "ngạt" or "ngất"). |
| BR-055 | Only the patient's own words (`other_notes`) are sent to the LLM, with the form's language (BR-073), which says nothing about the person. The other answers stay in the app: they make the digest line in code (BR-053). **No** name, email, phone number or date of birth from the account. A patient could still type one into their story; the demo notice (BR-062) asks them not to enter real information. |
| BR-056 | The AI points of every summary are shown with the label (the digest line, made by code, has none; with no AI points there is no label): "AI summary, not a diagnosis. Please confirm with the patient." / "Tóm tắt bằng AI, không phải chẩn đoán. Vui lòng xác nhận lại với bệnh nhân." |
| BR-057 | The job is **idempotent**: there is at most one summary per form, and running the job twice does not create two summaries or change a finished one. |
| BR-058 | *Deferred on 2026-12-10 (ADR-0002 Deferred).* Was: if the form has a newer version when the job starts, the summary becomes `skipped` and the LLM is not called. |
| BR-059 | *Deferred on 2026-12-10 (ADR-0002 Deferred).* Was: the doctor sees the newest `ready` summary by form version, marked **stale** when the form has a newer version. |

## 7. Data and privacy

| ID | Rule |
|---|---|
| BR-060 | The app uses **fake data only**. Every page shows, in its footer, in the page's language: "PreVisit is a portfolio demo with fake data. The AI summary never gives a diagnosis." / "PreVisit là bản demo, dùng dữ liệu giả. Bản tóm tắt AI không đưa ra chẩn đoán.", and the clinic's contact marked "[DEMO]" (BR-030). |
| BR-061 | Sensitive fields (form content, summary, password) are filtered from logs and error reports. Values in SQL logs are filtered only when prepared statements are on (the values are then binds, which `filter_attributes` filters); Query Log Tags turn prepared statements off, so they are off in every environment. Production logs at `info` and writes no SQL. |
| BR-062 | The intake form shows a notice above its fields, in the page's language: "This is a demo. Do not enter real health information." / "Đây là bản demo. Đừng nhập thông tin sức khoẻ thật." Reason: the summary uses the Gemini **free tier**, which may use what is sent to improve Google's products. |
| BR-063 | Every visitor gets the Rails **session cookie on the first page**, signed in or not. It holds the page's Content-Security-Policy nonce, made once per session, so the importmap runs on a first visit. It is an essential cookie: no personal data, no tracking, encrypted, and it is not the sign-in cookie. |
| BR-064 | **Nightly demo reset.** Every night at about 03:00 Vietnam time (03:17, GitHub Actions schedule), all data of the public demo is deleted, **visitors' own accounts too**, and the demo data is loaded again. One transaction: if loading the demo data fails, nothing is deleted. Ids are not restarted, so an old sign-in cookie can never match a session made after the reset; it leads to the sign-in page. An email still waiting for a deleted account is dropped, not retried. The sign-up page says it before the visitor signs up: "This is a demo: all data, including your account, is deleted every night at about 3:00 (Vietnam time)." / "Đây là bản demo: mọi dữ liệu, kể cả tài khoản của bạn, bị xoá mỗi đêm vào khoảng 3 giờ sáng (giờ Việt Nam)." In production it runs only on the demo database (`SEED_DEMO=1`). |
| BR-065 | **Display name (Account page).** A patient can set a display name on their Account page (`/en/account`, `/vi/account`). It is optional. Before it is checked: Unicode NFC (a name typed with combining accents is stored like the same name typed precomposed), spaces trimmed at both ends (Unicode spaces too), and a blank name becomes "not set" (`NULL`). Then: at most **40 characters** (counted after NFC), and no control characters (`\p{Cc}`, such as a line break or a tab) and no invisible format characters (`\p{Cf}`, such as a zero-width space or U+202E, which reverses the text after it). So emoji joined with U+200D (ZWJ), such as a family emoji, are refused; a single emoji is accepted. Vietnamese letters are kept as typed. PostgreSQL checks the length too (`users_display_name_check`: `NULL` or 1 to 40 characters). The name is always escaped when shown. The patient's header shows it, or the part of the email before "@" when it is not set; the letter in the circle comes from the name shown. **The doctor never sees it**: the doctor's pages show the patient's email, so a patient is never known to the doctor by a nickname. It is never sent to the LLM (BR-055). The page shows the email as read-only and says that demo data, the account too, is deleted every night (BR-064). Only patients have the page: a doctor gets a 404, a visitor who is not signed in goes to the sign-in page and comes back. Only the display name can be changed there. **Shared demo accounts are read-only:** the demo patients the seed script creates (`DemoAccounts`, found by their exact email addresses, never by `@example.com`, which anyone can sign up with) are shared by every visitor ("Try as a patient"), so their name is already set, the field is locked with a sentence that says why, and the server refuses a change. |

## 8. Language

| ID | Rule |
|---|---|
| BR-070 | The UI and emails are available in **English** and **Vietnamese**. Every text shown to users comes from the translation files (`config/locales/en.yml`, `vi.yml`), never from code. Both files have the same keys. |
| BR-071 | The language is part of the URL (`/en/...`, `/vi/...`). A URL without a language is redirected using the browser's `Accept-Language` (Vietnamese → `vi`, anything else → `en`). An unknown language in the URL is a 404. Every page has a link to the same page in the other language. |
| BR-072 | Every email contains **Vietnamese first, then English**, in one message. Links in an email keep the language of the page where the user started the action. |
| BR-073 | The AI summary is written in the **language the patient used to send the form**: the locale of that request (`en` or `vi`), saved on the form. Everything around the summary on the doctor's page (the "AI-generated" label, the status, "Retry") follows the **doctor's** UI language; only the summary text follows the form. |

---

## Change log

| Version | Date | Change |
|---|---|---|
| 0.16 | 2026-12-13 | v1.0 M12: new BR-065, the patient's display name on the Account page (NFC, trimmed, at most 40 characters, no `\p{Cc}` or `\p{Cf}`; the doctor never sees it; shared demo accounts read-only) |
| 0.15 | 2026-12-13 | v1.0 M5: new BR-064, the nightly demo reset (everything deleted, visitors' accounts too; one transaction; no id restart; told on the sign-up page) |
| 0.14 | 2026-12-12 | BR-052, no new behavior: records that 0.13 (PR #62) **changed the rule**. Before 0.13, "at most 4 calls per summary in all" could be read as 4 calls for the life of the summary; since 0.13 it is 4 calls per round, and each Retry by the doctor starts a new round. The code already gave each Retry a new job with 4 attempts before #62; the rate limit on Retry (5 in 10 minutes per doctor) bounds the total |
| 0.13 | 2026-12-11 | v1.0 free host (ADR-0008): BR-052 counts the LLM calls in the database (at most 4, so a lost retry gives no more), the doctor's Retry starts a new count, and a summary pending more than 10 minutes gets its job again when the job runner starts |
| 0.12 | 2026-12-11 | Release polish: BR-053 the AI points are written in the third person ("The patient" / "Bệnh nhân"), never "I" / "tôi"; BR-060 says what the footer really shows (the text was a banner that was never built) |
| 0.11 | 2026-12-11 | PR E, hardening: BR-006 refuses all-space and common passwords; BR-030 gives the clinic's phone and warns before booking a time that cannot be cancelled online (advisor's finding, owner's option A); new BR-063, the session cookie on the first page for the CSP nonce |
| 0.10 | 2026-12-11 | PR D (owner's choice B): BR-053 a digest line made by code plus 1 to 4 AI "•" points from the patient's own words, no LLM call without a story; BR-041 "in your own words"; BR-055 only the story is sent; BR-056 the label is on the AI points only |
| 0.9 | 2026-12-10 | BR-056: the label says "not a diagnosis", in English and Vietnamese (owner's wording) |
| 0.8 | 2026-12-10 | BR-052: at most 4 calls per summary, which errors fail at once, and Retry also for a summary pending more than 10 minutes (a lost job) |
| 0.7 | 2026-12-10 | Gemini free tier: BR-052 names `RESOURCE_EXHAUSTED` (HTTP 429) as a retryable error; new BR-062, a "demo, no real health information" notice on the intake form |
| 0.6 | 2026-12-10 | v0.2 scope cut (ADR-0002 Deferred): the form is sent once and cannot be edited. BR-042, BR-043, BR-045, BR-050, BR-051, BR-052, BR-054, BR-057 changed; BR-044, BR-058, BR-059 deferred. New BR-073: the summary is written in the form's language |
| 0.5 | 2026-12-07 | Email confirmation and no account enumeration: BR-002 and BR-006 changed, new BR-007 and BR-008, BR-072 emails in both languages (ADR-0005) |
| 0.4 | 2026-12-07 | English and Vietnamese UI (BR-070 to BR-072) |
| 0.3 | 2026-12-07 | Editable form with versions and versioned summaries (BR-042, BR-043, BR-044, BR-050, BR-051, BR-052, BR-054, BR-057). Fixed list for "when it started" (BR-041). Retry limits (BR-052). Soft delete of slots (BR-013). New: BR-058 (job skips old versions), BR-059 (doctor sees newest ready summary, "stale" mark) |
| 0.2 | 2026-11-17 | Confirmed all default values (BR-011, BR-021, BR-022, BR-041, BR-052, BR-054) |
| 0.1 | 2026-11-15 | First draft |
