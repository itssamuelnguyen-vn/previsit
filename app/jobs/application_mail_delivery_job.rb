# The job that sends every email (ApplicationMailer.delivery_job). The same as Rails' own, plus one rule: when the
# record an email was for no longer exists, the email is dropped, not retried. The nightly demo reset (BR-064)
# deletes every account, so an email still waiting in Sidekiq for a deleted user would otherwise fail with
# ActiveJob::DeserializationError and be retried by Sidekiq for about three weeks, for nothing.
#
# discard_on is declared after the parent's `rescue_from StandardError`, and Active Job looks for a handler from the
# last one declared, so this one wins for that error; every other error still goes to the mailer, as before.
class ApplicationMailDeliveryJob < ActionMailer::MailDeliveryJob
  discard_on ActiveJob::DeserializationError
end
