require "rails_helper"

# request.remote_ip behind Render and Cloudflare (config/cloudflare_ips.rb, ADR-0008). Every rate limit keyed by IP
# depends on it, and a session stores it (Session#ip_address), which is how these examples read it: a real sign in.
# Render's load balancer is on a private address (10.x); Cloudflare's edge on one of its published ranges.
RSpec.describe "Client IP behind Render and Cloudflare", type: :request do
  let(:user) { create(:user) }

  def sign_in_from(remote_addr, forwarded_for = nil)
    env = { "REMOTE_ADDR" => remote_addr }
    env["HTTP_X_FORWARDED_FOR"] = forwarded_for if forwarded_for
    # TEST FIXTURE ONLY — not a real secret
    post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }, env: env
    Session.last.ip_address
  end

  it "takes the address Cloudflare saw, not the one the client wrote to the left" do
    expect(sign_in_from("10.0.0.5", "6.6.6.6, 203.0.113.7, 162.158.162.146")).to eq("203.0.113.7")
  end

  it "trusts Cloudflare's IPv6 edges too" do
    expect(sign_in_from("10.0.0.5", "203.0.113.7, 2606:4700::6810:1")).to eq("203.0.113.7")
  end

  it "keeps Rails' own trusted proxies: Render's private load balancer is skipped" do
    expect(sign_in_from("10.0.0.5", "203.0.113.7")).to eq("203.0.113.7")
  end

  # Rails' own rule, kept on purpose (owner, 2026-12-12; ADR-0008): Rails does not check that REMOTE_ADDR is a proxy
  # before reading X-Forwarded-For, so a request that reached Puma directly could name its own IP. On Render none
  # does: every request crosses Cloudflare, which adds the real address on the right, and the example above shows a
  # client-written entry to its left is never used. A stricter middleware is in the PRD "Later" list.
  it "documents Rails' rule: a request that skips every proxy can name its own IP (not possible on Render)" do
    expect(sign_in_from("198.51.100.9", "6.6.6.6")).to eq("6.6.6.6")
  end

  it "counts a Cloudflare edge as the client when nothing stands before it (the old behavior, never a spoof)" do
    expect(sign_in_from("162.158.162.146")).to eq("162.158.162.146")
  end

  # config/forwarded_for_warning.rb: the silent alarm for the case above. The event only, never an IP (BR-061).
  describe "the warning when X-Forwarded-For comes from an address that is not a proxy" do
    before { allow(Rails.logger).to receive(:warn).and_call_original }

    def visit_from(remote_addr, forwarded_for = nil)
      env = { "REMOTE_ADDR" => remote_addr }
      env["HTTP_X_FORWARDED_FOR"] = forwarded_for if forwarded_for
      get root_path(locale: :en), env: env
    end

    it "logs it for a direct request that carries X-Forwarded-For, without any IP in the line", :aggregate_failures do
      visit_from("198.51.100.9", "6.6.6.6")

      expect(Rails.logger).to have_received(:warn).with(ForwardedForWarning::MESSAGE).once
      expect(ForwardedForWarning::MESSAGE).not_to match(/\d+\.\d+\.\d+\.\d+|[0-9a-f]*:[0-9a-f]*:/)
    end

    it "stays quiet behind Render's load balancer, behind a Cloudflare edge, and with no X-Forwarded-For" do
      visit_from("10.0.0.5", "203.0.113.7, 162.158.162.146")
      visit_from("162.158.162.146", "203.0.113.7")
      visit_from("198.51.100.9")

      expect(Rails.logger).not_to have_received(:warn).with(ForwardedForWarning::MESSAGE)
    end
  end

  it "has Cloudflare's published ranges, with the date they were fetched", :aggregate_failures do
    expect(CloudflareIps::V4.size).to eq(15)
    expect(CloudflareIps::V6.size).to eq(7)
    expect(Date.iso8601(CloudflareIps::FETCHED_ON)).to be_a(Date)
    expect(Rails.application.config.action_dispatch.trusted_proxies).to include(*ActionDispatch::RemoteIp::TRUSTED_PROXIES)
  end
end
