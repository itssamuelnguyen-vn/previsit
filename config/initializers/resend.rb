# Email in production through Resend's HTTP API (ADR-0009): Render Free blocks the SMTP ports. The key is the
# RESEND_API_KEY environment variable, typed in the Render dashboard; never in Git, not even encrypted.
Resend.api_key = ENV["RESEND_API_KEY"].presence

# The resend gem sends with HTTParty's top-level HTTParty.post and sets no timeout, so Net::HTTP's 60 s apply to each
# phase. Mail goes out in a Sidekiq job, and production runs one Sidekiq thread (ADR-0008): a call that hangs would
# hold up the AI summaries behind it. These limits apply to every top-level HTTParty call; resend is the only gem in
# Gemfile.lock that uses HTTParty. A timeout raises in the job, and Sidekiq tries it again later with the same
# idempotency key (ApplicationMailer), so a send that did reach Resend is not sent twice.
module ResendTimeouts
  OPEN = 5
  READ = 10
  WRITE = 10
end
HTTParty::Basement.open_timeout(ResendTimeouts::OPEN)
HTTParty::Basement.read_timeout(ResendTimeouts::READ)
HTTParty::Basement.write_timeout(ResendTimeouts::WRITE)

# Production with no RESEND_API_KEY (config/environments/production.rb): the app runs, and each email is dropped with a
# warning instead of failing its job, which Sidekiq would try 25 times for nothing. The warning names the mailer and
# action only, never the recipient (BR-061).
class ResendNotConfiguredDelivery
  def initialize(_settings) = nil

  def deliver!(mail)
    Rails.logger.warn("Email not sent: RESEND_API_KEY is not set (#{mail["X-PreVisit-Mail"]&.value || 'unknown mail'})")
  end
end

ActiveSupport.on_load(:action_mailer) do
  add_delivery_method :resend_not_configured, ResendNotConfiguredDelivery
end

if Rails.env.production? && Resend.api_key.nil? && !ENV["SECRET_KEY_BASE_DUMMY"]
  Rails.logger.warn("RESEND_API_KEY is not set: no email will be sent (sign-up confirmation, password reset)")
end
