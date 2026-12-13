require "rails_helper"

RSpec.describe DemoReset do
  include ActiveJob::TestHelper

  # db/seeds.rb prints one "Seeds: ..." line; kept out of the spec output.
  def reset(**options)
    result = nil
    expect { result = described_class.call(**options) }.to output(/Seeds:/).to_stdout
    result
  end

  let!(:visitor) { create(:user, email_address: "visitor@example.com") }
  let!(:visitor_appointment) { create(:appointment, patient: visitor) }

  describe "BR-064: every night all data is deleted, visitors' own accounts too, then the demo data comes back" do
    it "deletes the visitor's account and everything under it, and brings back the demo accounts and free times",
       :aggregate_failures do
      visitor.sessions.create!
      reset

      expect(User.exists?(visitor.id)).to be(false)
      expect(Appointment.exists?(visitor_appointment.id)).to be(false)
      expect(Session.where(user_id: visitor.id)).to be_empty
      expect(User.doctor.count).to eq(3)
      expect(User.patient.pluck(:email_address)).to contain_exactly("patient1@example.com", "patient2@example.com")
      expect(AvailabilitySlot.active.where(starts_at: Time.current..)).to exist
    end

    it "empties every table of the app, and keeps Rails' own tables, so the database still looks migrated",
       :aggregate_failures do
      tables = reset.tables

      expect(tables).to include("users", "sessions", "appointments", "intake_forms", "visit_summaries")
      expect(tables).not_to include("schema_migrations", "ar_internal_metadata")
      expect(ActiveRecord::Base.connection.select_value("SELECT count(*) FROM schema_migrations")).to be_positive
    end

    it "reports the row count of every table before and after, numbers only, for the workflow's log",
       :aggregate_failures do
      users_before = User.count
      result = reset

      expect(result.counts["users"]).to eq([ users_before, 5 ])
      expect(result.counts["appointments"].last).to eq(Appointment.count)
      expect(result.to_s).to include("users: #{users_before} → 5")
      expect(result.to_s).not_to include("@") # no email address, nor any other value from a row
    end

    it "never gives a new session the id of an old one, so an old sign-in cookie can never match it" do
      old_id = visitor.sessions.create!.id
      reset

      new_session = User.find_by!(email_address: "patient1@example.com").sessions.create!
      expect(new_session.id).to be > old_id
    end
  end

  describe "BR-064: one transaction" do
    it "keeps the old data when the seeds fail, so the site is never left empty", :aggregate_failures do
      expect { described_class.call(seed: -> { raise "seeds failed" }) }.to raise_error(RuntimeError, "seeds failed")

      expect(User.exists?(visitor.id)).to be(true)
      expect(Appointment.exists?(visitor_appointment.id)).to be(true)
    end
  end

  # The GitHub runner cannot reach Render's Key Value (ipAllowList: []), so the reset must not need Redis.
  # The CI job "test" also runs bin/rails demo:reset in production mode with Redis out of reach.
  describe "BR-064: database only, no Redis" do
    it "enqueues no job, sends no email and writes nothing to the cache", :aggregate_failures do
      expect(Rails.cache).not_to receive(:write)
      expect(Rails.cache).not_to receive(:increment)

      expect { reset }.not_to have_enqueued_job
      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  describe "BR-064: only on the demo database" do
    around do |example|
      saved = ENV.fetch("SEED_DEMO", nil)
      example.run
    ensure
      ENV["SEED_DEMO"] = saved
    end

    it "refuses in production without SEED_DEMO=1, and deletes nothing", :aggregate_failures do
      ENV.delete("SEED_DEMO")

      expect { described_class.call(env: "production", seed: -> { }) }.to raise_error(DemoReset::Refused)
      expect(User.exists?(visitor.id)).to be(true)
    end

    it "runs in production with SEED_DEMO=1" do
      ENV["SEED_DEMO"] = "1"

      described_class.call(env: "production", seed: -> { })
      expect(User.exists?(visitor.id)).to be(false)
    end
  end
end
