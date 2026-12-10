class ApplicationMailer < ActionMailer::Base
  # BR-072: every email has Vietnamese first, then English.
  MAIL_LOCALES = %i[vi en].freeze

  default from: -> { ENV.fetch("MAILER_FROM", "PreVisit <itssamuelnguyen@gmail.com>") }
  layout "mailer"

  private

  # Links in emails keep the locale of the request that sent them (ADR-0004).
  # deliver_later stores I18n.locale in the job and restores it when the mail is built.
  def default_url_options
    super.merge(locale: I18n.locale)
  end

  # "Vietnamese subject / English subject"
  def subject_in_both_languages(key)
    MAIL_LOCALES.map { |locale| I18n.t(key, locale: locale) }.join(" / ")
  end
end
