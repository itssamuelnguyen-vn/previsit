# Moves visitors from the app's other addresses to APP_URL (PRD F-08, ADR-0009): Render's own
# https://<service>.onrender.com, which keeps answering after the custom domain is added, and www. A 301 to APP_URL
# with the same path and query. The target is built from APP_URL, never from the Host header (Authentication's
# comment on Host headers). /up is left alone: Render's health check may use either address. Any other host goes on
# to HostAuthorization, which refuses it. Placed before HostAuthorization (config/environments/production.rb).
class CanonicalHost
  def initialize(app, canonical:, aliases:)
    @app = app
    @canonical = canonical
    @aliases = aliases.compact.map(&:downcase).uniq - [ canonical.host.downcase ]
  end

  def call(env)
    request = Rack::Request.new(env)
    return @app.call(env) unless @aliases.include?(request.host.to_s.downcase) && request.path != "/up"

    location = "#{@canonical.scheme}://#{@canonical.host}#{":#{@canonical.port}" unless @canonical.default_port == @canonical.port}#{request.fullpath}"
    [ 301, { "location" => location, "content-type" => "text/plain" }, [ "Moved to #{location}" ] ]
  end

  def aliases = @aliases

  # The addresses that lead to APP_URL: Render's own host (when APP_URL is another one) and the www twin of APP_URL.
  def self.aliases_for(app_url, render_external_url)
    render_host = render_external_url.presence && URI(render_external_url).host
    www = app_url.host.start_with?("www.") ? app_url.host.delete_prefix("www.") : "www.#{app_url.host}"
    [ render_host, www ]
  end
end
