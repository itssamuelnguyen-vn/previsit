class ApplicationMailer < ActionMailer::Base
  # BR-072: every email has Vietnamese first, then English.
  MAIL_LOCALES = %i[vi en].freeze

  # From a subdomain of the app's domain (ADR-0009): mail.previsit.io.vn is the sending domain verified on Resend, so
  # its reputation stays apart from the web domain. MAILER_FROM on the host overrides it.
  default from: -> { ENV.fetch("MAILER_FROM", "PreVisit <no-reply@mail.previsit.io.vn>") }
  layout "mailer"
  # Drops an email whose user was deleted (the nightly reset, BR-064) instead of retrying it.
  self.delivery_job = ApplicationMailDeliveryJob

  after_action :label_and_key_the_message

  # The one way the app sends email (ADR-0009): later, in a Sidekiq job, never inside the request. The send_id is made
  # here, once, and stored in the job's arguments, so every retry of that job builds the same idempotency key and
  # Resend sends the email once (it keeps a key for 24 hours). A second, wanted email (the confirmation link sent
  # again) gets a new send_id. spec/mailers/delivery_spec.rb checks that no other delivery call exists in app/.
  #
  #   RegistrationsMailer.deliver_later_once(:confirmation, user)
  def self.deliver_later_once(action, record, *args)
    with(send_id: SecureRandom.uuid, record_key: "#{record.model_name.singular}-#{record.id}")
      .public_send(action, record, *args).deliver_later
  end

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

  # The idempotency key: which email, for which record, which send. No email address in it (BR-061). The label names
  # the mailer and action for the log line when no API key is set (config/initializers/resend.rb).
  def label_and_key_the_message
    headers["X-PreVisit-Mail"] = "#{mailer_name}##{action_name}"
    return if params.blank? || params[:send_id].blank?

    message[:options] = { idempotency_key: [ mailer_name, action_name, params[:record_key], params[:send_id] ].join("/") }
  end
end
