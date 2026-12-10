# ADR-0004: English and Vietnamese UI, with the locale in the URL

- Status: Accepted (point 7 amended by ADR-0005: emails contain both languages)
- Date: 2026-12-07

## Context

The clinic is in Ho Chi Minh City (BR-014), and the project is also an English portfolio demo.
So the UI must work in **English and Vietnamese** in v1.0 (PRD F-07, BR-070).

We need to decide:

- how a request gets its locale,
- what a visitor sees before choosing a language,
- how the choice is kept from page to page,
- how wrong or unknown values are handled.

## Decision

1. **Two locales only**: `config.i18n.available_locales = %i[en vi]`, default `en`.
   Every user-facing text comes from `config/locales/en.yml` and `vi.yml` (no hard-coded text).
   Rails' own messages (validation errors, dates) come from the `rails-i18n` gem.
2. **The locale is in the URL**: `scope "(:locale)", locale: /en|vi/` in `config/routes.rb`.
   Pages are `/en/...` and `/vi/...`. `/up` (health check) and `/sidekiq` stay outside the scope.
3. **Per request, as the Rails Guides recommend**: the `Localization` concern has
   `around_action :switch_locale` with `I18n.with_locale`, so the locale is set for one request
   and reset afterwards. `default_url_options` returns `{ locale: I18n.locale }`, so route helpers
   and redirects keep the locale.
4. **A URL without a locale** (for example `/` or an old link): a GET is redirected to the same
   path with a locale. The locale comes from the `Accept-Language` header (tags tried by `q` value;
   only `en` and `vi` are accepted); if nothing matches, `en`. A non-GET without a locale is not
   redirected (a redirect would lose the form data); it uses the same header rule.
5. **Unknown values never raise**: `/xx/...` matches no route (404). A `?locale=xx` query value or a
   broken `Accept-Language` header is ignored and gives `en`. No cookie is used.
6. **Language switch**: the layout links to the same page in the other locale. After a POST that
   renders a form again, there is no GET page with that path, so the link goes to the home page.
7. **Emails** use the locale of the request that sent them. `deliver_later` stores `I18n.locale` in
   the job, and `ApplicationMailer#default_url_options` adds it to links.
8. **Missing translations raise** in development and test (`raise_on_missing_translations`).
9. `ApplicationController` includes `Localization` **before** `Authentication`, so the locale is set
   before the sign-in redirect is built.

## Alternatives considered

- **Cookie with the chosen locale.** Rejected. The URL does not show the language, a shared link can
  open in the wrong language, and caches must vary by cookie.
- **`users.locale` column.** Rejected for v1.0. Needs a migration, and visitors who are not signed in
  still need another way. Could be added later for emails sent by background jobs without a request.
- **`?locale=vi` query parameter** (the first example in the Rails Guides). Rejected. Easy to drop
  when building URLs, and less clean than a path prefix.
- **Subdomains** (`vi.previsit.example`). Rejected. Needs DNS and TLS setup for each language.
- **Accept-Language only, no URL.** Rejected. A user could not choose a language different from the
  browser's, and links would not show the language.

## Consequences

### Positive

- The language is visible and shareable in every URL. Back, refresh and bookmarks keep it.
- No state on the server or in a cookie.
- Unknown locales are 404, not errors.

### Negative

- Every route that has pages must be inside the `(:locale)` scope. A new route outside it will not
  get a locale.
- Request specs need a locale in route helpers. `spec/support/locale.rb` sets
  `default_url_options[:locale] = I18n.default_locale`, so `new_session_path` is `/en/session/new`.
- One extra redirect for a URL without a locale.
- `en.yml` and `vi.yml` must keep the same keys. A CI check is proposed separately.
- The language of the AI summary (v0.2) is not decided here (PRD open questions).

## Related

- `docs/business-rules.md`: BR-070 to BR-072
- `docs/product/PRD.md`: F-07
- Rails Guides, "Rails Internationalization (I18n) API", "Managing the Locale across Requests"
