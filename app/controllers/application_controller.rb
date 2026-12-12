class ApplicationController < ActionController::Base
  # Localization comes first: its around_action must set the locale before
  # Authentication can redirect to the sign-in page (that URL needs the locale).
  include Localization
  include Authentication
  include Pundit::Authorization

  # In the test environment every action must call `authorize` (or skip this on purpose), so a controller that
  # forgets authorization fails its specs instead of being open to everyone.
  after_action :verify_authorized, if: -> { Rails.env.test? }

  rescue_from Pundit::NotAuthorizedError, with: :user_not_authorized
  # No allow_browser (removed 2026-12-12, STATUS): its :modern set (Safari 17.2+, Chrome 120+) answered 406 to the
  # browsers inside Messenger, Zalo or LinkedIn on an older phone, where recruiters open the link. The app works with
  # plain HTML forms and needs no browser feature that blocking would protect; an old browser gets a plainer page,
  # never a refusal. spec/requests/browsers_spec.rb opens the home page with in-app browsers' User-Agents.

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  # Pages seen while signed in hold health data (forms, summaries, appointments). An after_action, so it also sees
  # a session resumed by a later before_action (the home page's).
  after_action :keep_out_of_caches, if: -> { Current.session }

  private

  # no-store: the browser and any proxy keep no copy, so "Back" after sign out asks the server again, which sends
  # the sign-in page. The layout adds Turbo's own "no-cache" meta tag for the same pages (Turbo's snapshot cache is
  # separate from the browser's).
  def keep_out_of_caches
    no_store
  end

  # Pundit calls current_user by default; the Rails 8 authentication generator keeps the user in Current.
  def pundit_user = Current.user

  # Always the home page, never "back": the Referer can be the forbidden page itself (a patient reloading
  # /schedule?week=...), and going back to it would loop until the browser stops (ERR_TOO_MANY_REDIRECTS).
  # rescue_from runs outside Localization's around_action, so I18n.with_locale has already ended here and the
  # locale is back to the default: set it again from the URL (only en or vi; anything else gives the default).
  def user_not_authorized
    locale = locale_from_params || I18n.default_locale
    I18n.with_locale(locale) do
      redirect_to root_path(locale: locale), alert: t("authorization.not_authorized"), status: :see_other
    end
  end
end
