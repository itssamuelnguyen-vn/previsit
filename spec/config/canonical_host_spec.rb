require "rails_helper"
require Rails.root.join("config/canonical_host")

# config/canonical_host.rb (PRD F-08, ADR-0009): Render's onrender.com address and www send visitors to APP_URL.
# Production only, so the middleware is built here around a tiny app.
RSpec.describe CanonicalHost do
  let(:app_url) { URI("https://previsit.io.vn") }
  let(:inner) { ->(_env) { [ 200, { "content-type" => "text/plain" }, [ "app" ] ] } }
  let(:middleware) { described_class.new(inner, canonical: app_url, aliases: described_class.aliases_for(app_url, "https://previsit-18hg.onrender.com")) }

  def get(url, headers = {}) = Rack::MockRequest.new(middleware).get(url, headers)

  it "sends Render's own address to APP_URL with a 301, keeping the path and the query", :aggregate_failures do
    response = get("https://previsit-18hg.onrender.com/vi/schedule?week=2026-12-14")

    expect(response.status).to eq(301)
    expect(response.location).to eq("https://previsit.io.vn/vi/schedule?week=2026-12-14")
  end

  it "sends www to the bare domain" do
    expect(get("https://www.previsit.io.vn/en").location).to eq("https://previsit.io.vn/en")
  end

  # Rack reads the host as HostAuthorization does, X-Forwarded-Host first: a forged one is not an alias, so the request
  # is passed on and HostAuthorization refuses it. No redirect ever points at a host from a header.
  it "never redirects to a host taken from a header", :aggregate_failures do
    response = get("https://previsit-18hg.onrender.com/en", "HTTP_X_FORWARDED_HOST" => "evil.example")

    expect(response.status).to eq(200)
    expect(response.location).to be_nil
  end

  it "leaves /up alone, so Render's health check gets its 200 on either address" do
    expect(get("https://previsit-18hg.onrender.com/up").status).to eq(200)
  end

  it "passes APP_URL itself and any other host on: HostAuthorization refuses the others", :aggregate_failures do
    expect(get("https://previsit.io.vn/en").status).to eq(200)
    expect(get("https://evil.example/en").status).to eq(200) # not this middleware's job
  end

  it "has no alias for Render's address while APP_URL is that address (no custom domain yet)" do
    render_url = URI("https://previsit-18hg.onrender.com")
    only_www = described_class.new(inner, canonical: render_url, aliases: described_class.aliases_for(render_url, render_url.to_s))

    expect(only_www.aliases).to eq([ "www.previsit-18hg.onrender.com" ])
  end
end
