require "ipaddr"

# Cloudflare's edge addresses (ADR-0008). Render puts Cloudflare in front of every web service, so a request reaches
# Rails from a Cloudflare edge, and Rails' request.remote_ip was that edge, not the visitor: the rate limits, keyed
# by IP, counted per edge (seen in production on 2026-12-12: one visitor arrived through 162.158.162.146 and .147,
# so 13 tries never reached the limit of 10). config/application.rb adds these ranges to Rails' trusted proxies.
#
# Source: https://www.cloudflare.com/ips-v4 and https://www.cloudflare.com/ips-v6, fetched on 2026-12-12. Check
# them again before every release (docs/release.md). A range missing here is safe: requests through it count
# together, per edge, as before; it never lets a visitor choose their IP.
module CloudflareIps
  FETCHED_ON = "2026-12-12"

  V4 = %w[
    173.245.48.0/20 103.21.244.0/22 103.22.200.0/22 103.31.4.0/22 141.101.64.0/18 108.162.192.0/18 190.93.240.0/20
    188.114.96.0/20 197.234.240.0/22 198.41.128.0/17 162.158.0.0/15 104.16.0.0/13 104.24.0.0/14 172.64.0.0/13
    131.0.72.0/22
  ].freeze

  V6 = %w[2400:cb00::/32 2606:4700::/32 2803:f800::/32 2405:b500::/32 2405:8100::/32 2a06:98c0::/29 2c0f:f248::/32].freeze

  RANGES = (V4 + V6).map { IPAddr.new(it) }.freeze
end
