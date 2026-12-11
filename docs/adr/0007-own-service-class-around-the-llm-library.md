# ADR-0007: Our own service class around the LLM library

- Status: Accepted
- Date: 2026-12-10

## Context

The AI pre-visit summary (F-05) calls an LLM: Gemini's free tier, through the `ruby_llm` gem (2.2). Three things
make this call different from the rest of the app:

- **It leaves the app.** Only the patient's own words may go out (BR-055; until 2026-12-11, all the form's answers), and nothing about the patient may reach the
  logs (BR-061).
- **It fails often and in many ways.** The free tier returns 429 `RESOURCE_EXHAUSTED` when its quota is used up;
  calls time out; the provider can refuse a request, or answer with no text when its safety filter blocks it.
  The job must know which errors are worth another try (BR-052).
- **It must never run in specs or CI.** There is no API key there (CLAUDE.md).

## Decision

1. **One class, `VisitSummaryWriter`, is the only code that calls the LLM.** Its method is
   `call(story:, locale:)` (until 2026-12-11 `call(answers:, locale:)`; since PR D the digest line is made by code,
   BR-053) and returns the AI text with its output token count (for the log). It takes no appointment or user, so it cannot send a
   name or an email: BR-055 holds by the method's shape, not by care.
2. **It turns the library's errors into two of ours**, each with a short code the doctor's page translates:
   `RetryableError` (rate limit, timeout, outage) and `PermanentError` (no or bad key, unknown model, refused
   request, any other library error, an empty or filtered answer). The job knows only these two.
3. **The prompt lives there too** (BR-053, BR-073): restate only, no diagnosis, the form's language, and the
   patient's text in its own block, read as data and never as instructions.
4. **The library is configured once** (`config/initializers/ruby_llm.rb`): its own retries off (the job retries,
   at most 4 calls), a 30-second timeout, log level `warn`, error messages redacted (a provider's message can quote
   the request). The model is a setting, not code.
5. **Specs stub at this boundary.** Job and request specs stub `VisitSummaryWriter`; its own spec stubs
   `RubyLLM.chat` with instance doubles, so RSpec checks that every stubbed method exists in the gem.

## Alternatives considered

- **Call `RubyLLM.chat` straight from the job.** Less code, but the job would know Gemini's errors, the prompt and
  the gem's API, and every job spec would stub the gem's chain of methods. Changing the provider or the library
  would touch the job.
- **Another provider or several with fallback** (PRD "Later"). The class is the one place to add it.
- **Let the gem retry.** It retries by default; with the job's own retries, one summary could cost 16 calls and use
  up the free tier. One place retries: the job, because it can wait between attempts without holding a worker.

## Consequences

### Positive

- Changing the model is a setting; changing the provider or the library touches one class and its spec.
- BR-055 and BR-061 are enforced in one small, tested place.
- CI needs no key and never reaches the network.

### Negative

- A thin layer to keep up to date with the gem's error classes (pinned to `~> 2.2`: 2.1 raised a raw
  `Faraday::TimeoutError`, 2.2 wraps it in `RubyLLM::ConnectionError`).
- The free tier may use what is sent to improve the provider's products: the form warns about it (BR-062), and
  real use needs a paid tier first (PRD "Later").

## Related

- `docs/business-rules.md`: BR-052, BR-053, BR-055, BR-061, BR-062, BR-073
- `docs/architecture/data-model.md`: "Summary job", "Retry (doctor)"
- ADR-0002 (Deferred): enqueue after commit, conditional status updates
