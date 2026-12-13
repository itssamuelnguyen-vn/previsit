require "active_support/core_ext/integer/time"

# APP_URL (PRD F-08): the one public address of the app, for mailer links and the allowed Host header. When it is not
# set, Render's own address (RENDER_EXTERNAL_URL, https://<service>.onrender.com, set by Render on every web
# service): the first deploy needs no guess of that address, and the owner's domain later is APP_URL (M4). Only one
# of them is ever allowed, never both. Required, except while the Docker image is built (assets:precompile runs with
# SECRET_KEY_BASE_DUMMY and no environment).
APP_URL = URI(
  ENV["APP_URL"].presence || ENV["RENDER_EXTERNAL_URL"].presence ||
    (ENV["SECRET_KEY_BASE_DUMMY"] ? "https://build.invalid" : raise(KeyError, "APP_URL is not set (nor RENDER_EXTERNAL_URL)"))
)

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Turn on fragment caching in view templates.
  config.action_controller.perform_caching = true

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # Store uploaded files on the local file system (see config/storage.yml for options).
  config.active_storage.service = :local

  # Render ends TLS in front of the app (ADR-0008): trust it, then send HTTPS only, with HSTS and secure cookies.
  config.assume_ssl = true
  config.force_ssl = true

  # The host's health check calls /up over plain HTTP: no redirect for it.
  config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Log to STDOUT with the current request id as a default log tag.
  config.log_tags = [ :request_id ]
  config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)

  # Change to "debug" to log everything (including potentially personally-identifiable information!).
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Redis, the same Key Value instance as Sidekiq (ADR-0008). Short timeouts, a pool per Puma thread, and a warning
  # in the log when Redis fails: Rails then returns nil and every rate limit is open until Redis answers.
  require_relative "../production_cache"
  config.cache_store = :redis_cache_store, ProductionCache.options(
    url: ENV["REDIS_URL"], threads: Integer(ENV.fetch("RAILS_MAX_THREADS", 3))
  )

  # Ignore bad email addresses and do not raise email delivery errors.
  # Set this to true and configure the email server for immediate delivery to raise delivery errors.
  # config.action_mailer.raise_delivery_errors = false

  # Mailer links use APP_URL, never the request's Host header (PRD F-08). ApplicationMailer adds the locale.
  config.action_mailer.default_url_options = { host: APP_URL.host, protocol: APP_URL.scheme }

  # No SMTP: Render Free blocks its ports. Email goes through Resend's HTTP API (delivery_method below, ADR-0009).

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [ :id ]

  # Only APP_URL's host (PRD F-08): a request with another Host header is refused, so no link or redirect can be built
  # from a host an attacker chose. The health check reaches /up through the host's own address: not checked.
  config.hosts = [ APP_URL.host ]
  # The same address in the pages' share tags (og:url, og:image; PRD F-08).
  config.x.app_url = APP_URL
  config.host_authorization = { exclude: ->(request) { request.path == "/up" } }

  # Render's own onrender.com address and www lead to APP_URL with a 301, before the host check refuses them
  # (config/canonical_host.rb). With no custom domain yet, APP_URL is Render's address: only www is an alias.
  require_relative "../canonical_host"
  config.middleware.insert_before ActionDispatch::HostAuthorization, CanonicalHost,
                                  canonical: APP_URL, aliases: CanonicalHost.aliases_for(APP_URL, ENV["RENDER_EXTERNAL_URL"])

  # Email through Resend's HTTP API (ADR-0009, config/initializers/resend.rb). With no RESEND_API_KEY the app still
  # runs: each email is dropped with a warning in the log.
  config.action_mailer.delivery_method = ENV["RESEND_API_KEY"].present? ? :resend : :resend_not_configured
end
