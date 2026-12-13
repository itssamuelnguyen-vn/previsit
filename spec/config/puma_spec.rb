require "rails_helper"
require "puma/configuration"

# config/puma.rb with Sidekiq inside Puma (ADR-0008). Sidekiq starts in Puma's after_booted hook, which must run in
# the process that serves requests: single mode. The first deploy ran in cluster mode because Render sets
# WEB_CONCURRENCY=1, which Puma reads as one worker.
RSpec.describe "config/puma.rb" do
  # Loads the file the way Puma does, with these environment variables, then puts ENV back.
  def puma_workers(env)
    saved = env.keys.to_h { [ it, ENV[it] ] }
    env.each { |key, value| ENV[key] = value }
    config = Puma::Configuration.new({ config_files: [ Rails.root.join("config/puma.rb").to_s ] }, {}, ENV)
    config.clamp
    config.options[:workers]
  ensure
    saved.each { |key, value| ENV[key] = value }
  end

  describe "with SIDEKIQ_EMBED=1" do
    it "runs in single mode even when the host sets WEB_CONCURRENCY=1" do
      expect(puma_workers("SIDEKIQ_EMBED" => "1", "WEB_CONCURRENCY" => "1")).to eq(0)
    end

    it "runs in single mode when WEB_CONCURRENCY is unset or 0", :aggregate_failures do
      expect(puma_workers("SIDEKIQ_EMBED" => "1", "WEB_CONCURRENCY" => nil)).to eq(0)
      expect(puma_workers("SIDEKIQ_EMBED" => "1", "WEB_CONCURRENCY" => "0")).to eq(0)
    end

    it "refuses more than one worker loudly, rather than running Sidekiq in the wrong process" do
      expect { puma_workers("SIDEKIQ_EMBED" => "1", "WEB_CONCURRENCY" => "2") }
        .to raise_error(RuntimeError, /needs Puma in single mode/)
    end
  end
end
