require "ipaddr"

# A silent alarm for the one case where request.remote_ip can be chosen by a client (ADR-0008). Rails reads
# X-Forwarded-For without checking that REMOTE_ADDR is a proxy, so a request that reached Puma without crossing
# Render's load balancer or Cloudflare could name its own IP and slip past the rate limits. On Render that should
# never happen. This logs a warning when it does: the event only, never an IP (BR-061). Seeing it means it is time
# for the stricter middleware in the PRD "Later" list (drop X-Forwarded-For from such requests).
class ForwardedForWarning
  MESSAGE = "ForwardedForWarning: X-Forwarded-For from an address that is not a trusted proxy; " \
            "remote_ip believes it anyway (ADR-0008)".freeze

  def initialize(app, trusted_proxies)
    @app = app
    @trusted_proxies = trusted_proxies
  end

  def call(env)
    Rails.logger.warn(MESSAGE) if env["HTTP_X_FORWARDED_FOR"].to_s.strip != "" && !trusted?(env["REMOTE_ADDR"])
    @app.call(env)
  end

  private

  def trusted?(address)
    ip = IPAddr.new(address.to_s)
    @trusted_proxies.any? { it.include?(ip) }
  rescue IPAddr::Error
    false
  end
end
