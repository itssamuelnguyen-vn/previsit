# Request specs: route helpers add the default locale, so new_session_path is "/en/session/new".
# Pass another locale when a spec needs it: new_session_path(locale: :vi).
RSpec.configure do |config|
  config.before(type: :request) do
    default_url_options[:locale] = I18n.default_locale
  end
end
