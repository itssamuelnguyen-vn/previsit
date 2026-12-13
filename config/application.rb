require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_mailbox/engine"
require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

require_relative "cloudflare_ips"
require_relative "forwarded_for_warning"

module Previsit
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # BR-014: times are read and shown in the clinic time zone. The database still stores UTC
    # (active_record.default_timezone stays :utc, the Rails default).
    config.time_zone = "Asia/Ho_Chi_Minh"
    # config.eager_load_paths << Rails.root.join("extras")

    # Don't generate system test files.
    config.generators.system_tests = nil

    # We only write model specs and request specs (see CLAUDE.md).
    config.generators do |g|
      g.test_framework :rspec, view_specs: false, helper_specs: false
    end

    config.active_job.queue_adapter = :sidekiq

    # The Gemini model of the AI summary (F-05). A setting, not code: another model needs no code change. It must be
    # in ruby_llm's model list (a spec checks it) and in the Gemini free tier (checked by hand with the real key).
    config.x.visit_summary_model = ENV.fetch("VISIT_SUMMARY_MODEL", "gemini-3.5-flash-lite")

    # One-click demo sign in (DemoSessionsController): on in development, off in test and production unless
    # DEMO_LOGIN=1. Off, its route does not exist and no button is shown. A class method, so a spec can check every
    # environment without loading it.
    def self.demo_login_enabled?(rails_env, value)
      value.nil? ? rails_env.to_s == "development" : value == "1"
    end
    config.x.demo_login = demo_login_enabled?(Rails.env, ENV["DEMO_LOGIN"])

    # BR-070, ADR-0004: the UI is in English and Vietnamese. Only these two locales are accepted.
    config.i18n.available_locales = %i[en vi]
    config.i18n.default_locale = :en

    # request.remote_ip behind Render's proxy and Cloudflare (ADR-0008): Rails' own trusted proxies (private ranges,
    # where Render's load balancer is) plus Cloudflare's edges. Rails reads X-Forwarded-For from the right and skips
    # trusted addresses, so remote_ip is the address Cloudflare itself added, never one a client wrote further left.
    # A request from an address outside these lists is not a proxy: its X-Forwarded-For is ignored.
    config.action_dispatch.trusted_proxies = ActionDispatch::RemoteIp::TRUSTED_PROXIES + CloudflareIps::RANGES
    # Rails believes X-Forwarded-For even from an address that is not a proxy; on Render no request can arrive that
    # way. A warning in the log if one ever does (config/forwarded_for_warning.rb).
    config.middleware.insert_before ActionDispatch::RemoteIp, ForwardedForWarning, config.action_dispatch.trusted_proxies

    # The app has no image uploads, and image_processing was removed in PR #16.
    # Without this, Rails tries the default :vips processor and logs a warning at boot.
    config.active_storage.variant_processor = :disabled

    # PRD F-08: the app's public address, for absolute URLs in pages (og:url, og:image), never request.base_url. The
    # address bin/dev serves; production sets APP_URL's value (config/environments/production.rb), test its own.
    config.x.app_url = URI("http://localhost:3000")
  end
end
