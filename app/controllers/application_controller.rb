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
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  private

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
