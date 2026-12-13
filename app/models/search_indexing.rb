# PRD F-08, trimmed (v1.0 M8): the only pages search engines may index, by "controller#action", each with its key in
# the `seo` section of the locale files (title, description). Every other page gets <meta name="robots"
# content="noindex"> from the layout, so a page added later is hidden until it is listed here.
#
# By action, not by URL: a page with a token (/passwords/:token/edit) has endless URLs but one action, and a sign-in
# form shown again after a wrong password is sessions#create, so it is not indexed. robots.txt blocks nothing: a
# crawler that may not read a page never sees its noindex, and the URL can still be listed from a link elsewhere.
module SearchIndexing
  ALLOWLIST = {
    "home#index" => :home,
    "sessions#new" => :sign_in,
    "registrations#new" => :sign_up
  }.freeze

  OG_LOCALES = { en: "en_US", vi: "vi_VN" }.freeze

  def self.page_key(controller_path, action_name)
    ALLOWLIST["#{controller_path}##{action_name}"]
  end
end
