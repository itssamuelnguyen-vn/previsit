# PRD F-08: what the layout's <head> says to search engines and to link previews (SearchIndexing).
module SearchIndexingHelper
  # The `seo` key of this page when it may be indexed (:home, :sign_in, :sign_up), otherwise nil.
  def indexable_page_key
    SearchIndexing.page_key(controller_path, action_name)
  end

  # The <title>: an indexed page has its own full title (seo.<key>.title); any other page is "<its title> · PreVisit".
  def document_title
    key = indexable_page_key
    key ? t("seo.#{key}.title") : [ content_for(:title), "PreVisit" ].compact_blank.join(" · ")
  end

  # An absolute URL on the app's public address (config.x.app_url), never on the request's Host header. Without the
  # query string: tracking parameters such as ?utm_source=... do not make another page.
  def public_url(path)
    Rails.configuration.x.app_url.to_s.chomp("/") + path
  end
end
