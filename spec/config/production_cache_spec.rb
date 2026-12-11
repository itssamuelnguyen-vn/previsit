require "rails_helper"
require Rails.root.join("config/production_cache")

# The production cache store (config/production_cache.rb, ADR-0008), on a real Redis: CI runs a Redis service, and
# development has one in compose.yml. Specs and development use :memory_store, so these examples are the only proof
# of how rate_limit behaves on the store production uses. Each one calls the store the way rate_limit does:
# store.increment(key, 1, expires_in: within).
RSpec.describe ProductionCache do
  let(:real_redis_url) { ENV.fetch("REDIS_URL", "redis://localhost:6379/0") }
  let(:redis_url) { real_redis_url }
  # A client of its own to read expiries and clean up, also when the store points at a Redis that does not answer.
  let(:redis) { Redis.new(url: real_redis_url) }
  let(:store) { ActiveSupport::Cache::RedisCacheStore.new(**described_class.options(url: redis_url, threads: 3), namespace: "spec-production-cache") }
  let(:key) { "rate-limit:sessions:create:203.0.113.7" }

  def ttl_ms(name) = redis.pttl("spec-production-cache:#{name}")

  after do
    redis.scan_each(match: "spec-production-cache:*").each { redis.del(it) }
    redis.close
  end

  # The advisor was locked out of the demo sign in for about 9 minutes in development (STATUS, v0.2): a window that
  # restarts on every attempt would do that. Redis must keep the first attempt's expiry (EXPIRE ... NX).
  describe "a rate_limit window on Redis" do
    it "is fixed: a later attempt does not move the expiry", :aggregate_failures do
      expect(store.increment(key, 1, expires_in: 3.minutes)).to eq(1)
      # Two minutes later, one minute of the window is left.
      redis.expire("spec-production-cache:#{key}", 60)

      expect(store.increment(key, 1, expires_in: 3.minutes)).to eq(2)
      expect(ttl_ms(key)).to be_between(1, 60_000)
    end

    it "starts again from 1 once the window has expired" do
      store.increment(key, 1, expires_in: 3.minutes)
      redis.del("spec-production-cache:#{key}")

      expect(store.increment(key, 1, expires_in: 3.minutes)).to eq(1)
    end
  end

  # Key Value is set to noeviction so Sidekiq never loses a job: an entry with no expiry would stay for good.
  it "gives an entry written with no expires_in the default expiry of one day" do
    store.write("no-expiry", "x")

    expect(ttl_ms("no-expiry")).to be_between(1.day.in_milliseconds - 60_000, 1.day.in_milliseconds)
  end

  # Fail-open (ADR-0008): Rails returns nil, and rate_limit's `count && count > to` lets the request through.
  describe "when Redis does not answer" do
    let(:redis_url) { "redis://127.0.0.1:1/0" } # nothing listens on port 1

    it "returns nil instead of raising, so the rate limit is open" do
      expect(store.increment(key, 1, expires_in: 3.minutes)).to be_nil
    end

    it "logs a warning with the error class, never the key (which can hold an email address)", :aggregate_failures do
      logged = []
      allow(Rails.logger).to receive(:warn) { |message| logged << message }
      store.increment("rate-limit:registrations:create:per-email:an.nguyen@example.com", 1, expires_in: 1.hour)

      expect(logged).to contain_exactly(a_string_matching(/\AProductionCache: increment failed \(\S+\); rate limits are open/))
      expect(logged.join).not_to include("an.nguyen@example.com")
    end

    it "gives up within about a second, so a request does not hang" do
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      store.increment(key, 1, expires_in: 3.minutes)

      expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 2.5
    end
  end
end
