require "rails_helper"

# The rate limits keyed by IP (sessions, registrations, passwords, demo sign in), as production sees requests:
# through Render's load balancer and Cloudflare edges that change from one request to the next. The advisor's check
# of 2026-12-12 found 13 sign-in tries from one visitor, through two edges, never limited (ADR-0008). Each example
# sends 10 allowed tries alternating two edges, then an 11th that must be refused; another visitor through the same
# edges is not limited. Uses the memory store of spec/support/cache.rb.
RSpec.describe "Rate limits behind Cloudflare", type: :request do
  EDGES = %w[162.158.162.146 162.158.162.147].freeze

  def through_cloudflare(client, try) = { "REMOTE_ADDR" => "10.0.0.5", "HTTP_X_FORWARDED_FOR" => "#{client}, #{EDGES[try % 2]}" }

  def refused? = response.redirect? && flash[:alert] == I18n.t("rate_limit.try_again_later")

  shared_examples "a limit of 10 tries in 3 minutes per visitor" do
    it "refuses the 11th try from one visitor whose requests cross two Cloudflare edges", :aggregate_failures do
      10.times do |try|
        attempt(try, through_cloudflare("203.0.113.7", try))
        expect(refused?).to be(false), "try #{try + 1} was refused"
      end

      attempt(10, through_cloudflare("203.0.113.7", 10))
      expect(refused?).to be(true)
    end

    it "does not refuse another visitor who comes through the same edges" do
      10.times { |try| attempt(try, through_cloudflare("203.0.113.7", try)) }

      attempt(10, through_cloudflare("198.51.100.20", 10))
      expect(refused?).to be(false)
    end
  end

  describe "POST /session (sign in)" do
    let(:user) { create(:user, email_address: "ratelimit-check@example.com") }

    def attempt(_try, env) = post session_path, params: { email_address: user.email_address, password: "wrong-pass-123" }, env: env

    it_behaves_like "a limit of 10 tries in 3 minutes per visitor"
  end

  describe "POST /registration (sign up)" do
    # A new email each time: the per-email limit (5 an hour) must not be the one that refuses.
    # TEST FIXTURE ONLY — not a real secret
    def attempt(try, env)
      post registration_path, env: env,
        params: { user: { email_address: "visitor#{try}@example.com", password: "fixture-pass-123", password_confirmation: "fixture-pass-123" } }
    end

    it_behaves_like "a limit of 10 tries in 3 minutes per visitor"
  end

  describe "POST /passwords (password reset)" do
    def attempt(_try, env) = post passwords_path, params: { email_address: "nobody@example.com" }, env: env

    it_behaves_like "a limit of 10 tries in 3 minutes per visitor"
  end

  describe "POST /demo_login (demo sign in)" do
    around do |example|
      original = Rails.configuration.x.demo_login
      Rails.configuration.x.demo_login = true
      example.run
    ensure
      Rails.configuration.x.demo_login = original
    end

    before do
      create(:user, email_address: "patient1@example.com")
    end

    def attempt(_try, env) = post demo_login_path(role: "patient"), env: env

    it_behaves_like "a limit of 10 tries in 3 minutes per visitor"
  end
end
