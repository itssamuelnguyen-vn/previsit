# BR-071, ADR-0004. The locale lives in the URL: /en/... or /vi/...
# Follows the Rails Guides pattern: an around_action with I18n.with_locale, so the locale
# is set for this request only and is reset afterwards, even when the action raises.
module Localization
  extend ActiveSupport::Concern

  included do
    around_action :switch_locale
  end

  private

  def switch_locale(&action)
    locale = locale_from_params

    # A GET without a locale in the URL (for example "/") is sent to the same page with one.
    if locale.nil? && (request.get? || request.head?)
      return redirect_to localized_fullpath(locale_from_accept_language || I18n.default_locale)
    end

    I18n.with_locale(locale || locale_from_accept_language || I18n.default_locale, &action)
  end

  # Route helpers (and redirects) add the current locale automatically.
  def default_url_options
    { locale: I18n.locale }
  end

  def locale_from_params
    params[:locale].presence_in(available_locale_names)
  end

  # "vi-VN,vi;q=0.9,en;q=0.8" -> "vi". Language tags are tried by quality value (q), highest first.
  # Anything that is not en or vi, or a broken header, gives nil (then the default, en).
  def locale_from_accept_language
    entries = request.headers["Accept-Language"].to_s.split(",").filter_map do |entry|
      tag, *options = entry.split(";").map(&:strip)
      language = tag.to_s.split("-").first.to_s.downcase
      q_option = options.find { |option| option.start_with?("q=") }
      quality = q_option ? q_option.delete_prefix("q=").to_f : 1.0
      [ language, quality ] if language.present? && quality.positive?
    end

    entries.each_with_index
           .sort_by { |(_language, quality), index| [ -quality, index ] }
           .map { |(language, _quality), _index| language }
           .find { |language| available_locale_names.include?(language) }
  end

  def available_locale_names
    I18n.available_locales.map(&:to_s)
  end

  def localized_fullpath(locale)
    path = request.fullpath
    path == "/" ? "/#{locale}" : "/#{locale}#{path}"
  end
end
