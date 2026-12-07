class ApplicationMailer < ActionMailer::Base
  default from: "from@example.com"
  layout "mailer"

  private

  # Links in emails keep the locale of the request that sent them (ADR-0004).
  # deliver_later stores I18n.locale in the job and restores it when the mail is built.
  def default_url_options
    super.merge(locale: I18n.locale)
  end
end
