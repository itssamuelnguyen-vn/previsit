class ApplicationController < ActionController::Base
  # Localization comes first: its around_action must set the locale before
  # Authentication can redirect to the sign-in page (that URL needs the locale).
  include Localization
  include Authentication
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes
end
