require "rails_helper"
require "socket"

# How the app's email leaves (ADR-0009): only through ApplicationMailer.deliver_later_once, in a job, with an
# idempotency key that a retry repeats; Resend's HTTP API with time limits; no crash and no address in the log when
# RESEND_API_KEY is missing. No example reaches Resend: the API is stubbed or a local socket stands in for it.
RSpec.describe "Email delivery" do
  include ActiveJob::TestHelper

  let(:user) { create(:user, email_address: "an.nguyen@example.com") }

  def key_of(mail) = mail[:options]&.unparsed_value&.dig(:idempotency_key)

  describe "the one way to send" do
    it "never calls deliver_later or deliver_now outside ApplicationMailer, so every email gets a key" do
      callers = Rails.root.glob("app/**/*.rb").reject { it.to_s.end_with?("app/mailers/application_mailer.rb") }
                     .select { it.read.match?(/\.deliver_(later|now)\b/) }

      expect(callers.map { it.relative_path_from(Rails.root).to_s }).to be_empty
    end

    it "sends in a job, not inside the request" do
      expect { RegistrationsMailer.deliver_later_once(:confirmation, user) }
        .to have_enqueued_job(ApplicationMailDeliveryJob)
      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  # The nightly reset (BR-064) deletes every account, perhaps while a confirmation or reset email still waits in
  # Sidekiq. The job cannot load its user any more (ActiveJob::DeserializationError): it is dropped, not retried.
  describe "an email whose user was deleted before it was sent (BR-064)" do
    it "is dropped by the delivery job, with no error and no retry", :aggregate_failures do
      RegistrationsMailer.deliver_later_once(:confirmation, user)
      user.delete

      expect { perform_enqueued_jobs }.not_to raise_error
      expect(ActionMailer::Base.deliveries).to be_empty
      expect(enqueued_jobs).to be_empty # a retry would be enqueued again
    end

    it "is the job every mailer uses, including the ones that send to users" do
      expect([ RegistrationsMailer, PasswordsMailer ].map(&:delivery_job)).to all(eq(ApplicationMailDeliveryJob))
    end
  end

  describe "the idempotency key" do
    it "names the email, the record and the send, with no email address in it", :aggregate_failures do
      perform_enqueued_jobs { PasswordsMailer.deliver_later_once(:reset, user) }

      key = key_of(ActionMailer::Base.deliveries.sole)
      expect(key).to match(%r{\Apasswords_mailer/reset/user-#{user.id}/\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z})
      expect(key).not_to include("@")
    end

    it "is the same when the job runs again (a retry), so Resend sends the email once" do
      RegistrationsMailer.deliver_later_once(:confirmation, user)
      job = enqueued_jobs.sole
      2.times { ApplicationMailDeliveryJob.perform_now(*ActiveJob::Arguments.deserialize(job[:args])) }

      expect(ActionMailer::Base.deliveries.map { key_of(it) }.uniq.size).to eq(1)
    end

    it "is new for a second, wanted email (the confirmation link sent again)" do
      perform_enqueued_jobs { 2.times { RegistrationsMailer.deliver_later_once(:confirmation, user) } }

      expect(ActionMailer::Base.deliveries.map { key_of(it) }.uniq.size).to eq(2)
    end

    it "reaches Resend's API as its idempotency key" do
      allow(Resend).to receive(:api_key).and_return("re_test_fake")
      allow(Resend::Emails).to receive(:send).and_return({ id: "email-id" })
      perform_enqueued_jobs { PasswordsMailer.deliver_later_once(:reset, user) } # builds the mail; the test method keeps it
      mail = ActionMailer::Base.deliveries.sole

      Resend::Mailer.new({}).deliver!(mail)

      expect(Resend::Emails).to have_received(:send).with(hash_including(to: [ "an.nguyen@example.com" ]), options: { idempotency_key: key_of(mail) })
    end
  end

  describe "time limits on Resend's API" do
    it "sets open, read and write timeouts on the HTTParty calls the resend gem makes" do
      expect(HTTParty::Basement.default_options).to include(open_timeout: 5, read_timeout: 10, write_timeout: 10)
    end

    # A server that accepts the connection and never answers, like a hung API. The read timeout is lowered for the
    # example only, so it ends in a second; the point is that the gem's request obeys HTTParty::Basement's limit.
    it "gives up on an API that never answers instead of holding the Sidekiq thread" do
      server = TCPServer.new("127.0.0.1", 0)
      hanging = Thread.new { client = server.accept; sleep 5; client.close }
      original = HTTParty::Basement.default_options[:read_timeout]
      HTTParty::Basement.read_timeout(0.5)
      stub_const("Resend::Request::BASE_URL", "http://127.0.0.1:#{server.addr[1]}/")
      allow(Resend).to receive(:api_key).and_return("re_test_fake")

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      expect { Resend::Emails.send({ from: "a@example.com", to: [ "b@example.com" ], subject: "s", text: "t" }) }
        .to raise_error(Net::ReadTimeout)
      expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 3
    ensure
      HTTParty::Basement.read_timeout(original)
      hanging&.kill
      server&.close
    end
  end

  describe "production with no RESEND_API_KEY" do
    around do |example|
      original = ActionMailer::Base.delivery_method
      ActionMailer::Base.delivery_method = :resend_not_configured
      example.run
    ensure
      ActionMailer::Base.delivery_method = original
    end

    it "drops the email with a warning naming the mailer, never the address, and the job does not fail", :aggregate_failures do
      allow(Rails.logger).to receive(:warn).and_call_original

      expect { perform_enqueued_jobs { RegistrationsMailer.deliver_later_once(:confirmation, user) } }.not_to raise_error

      expect(Rails.logger).to have_received(:warn).with("Email not sent: RESEND_API_KEY is not set (registrations_mailer#confirmation)")
      expect(Rails.logger).not_to have_received(:warn).with(a_string_including("@"))
    end
  end

  # Production logs at info (config/environments/production.rb). Rails 8.1 logs a delivery, and the whole message with
  # its recipients, only when the logger is at debug (ActionMailer::LogSubscriber); the job's lines show GlobalIDs.
  # Checked at info level, through the real job.
  it "writes no recipient address to an info-level log", :aggregate_failures do
    output = StringIO.new
    logger = ActiveSupport::Logger.new(output, level: :info)
    loggers = [ ActionMailer::Base, ActiveJob::Base ].index_with(&:logger)
    loggers.each_key { it.logger = logger }

    perform_enqueued_jobs { RegistrationsMailer.deliver_later_once(:confirmation, user) }

    expect(output.string).to include("Performed ApplicationMailDeliveryJob")
    expect(output.string).not_to include("an.nguyen@example.com")
  ensure
    loggers&.each { |klass, original| klass.logger = original }
  end
end
