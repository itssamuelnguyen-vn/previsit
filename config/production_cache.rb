# Options of the production cache store, on the Redis that Sidekiq uses too (ADR-0008). Kept in a file of its own
# so spec/config/production_cache_spec.rb builds the very store production builds. Rails.cache is used only by
# rate_limit (sign in, sign up, password reset, demo sign in, summary Retry).
module ProductionCache
  # Every entry expires, even one written with no expires_in: the instance is small and set to noeviction (Sidekiq
  # must never lose a job), so an entry that never expires would fill it for good.
  DEFAULT_EXPIRES_IN = 1.day

  # Rails swallows Redis errors in the cache and returns nil, and rate_limit counts nil as "not over the limit": the
  # limits are open (fail-open) while Redis fails. A warning in the log is how anyone knows. The error class only:
  # the message can carry the cache key, and a rate limit key can hold an email address (BR-061).
  ERROR_HANDLER = lambda do |method:, returning:, exception:|
    Rails.logger.warn("ProductionCache: #{method} failed (#{exception.class}); rate limits are open until Redis answers")
  end

  # threads: Puma's thread count. Only requests use the cache, so one connection per thread is enough.
  def self.options(url:, threads:)
    {
      url: url,
      # About one second each, so a Key Value incident slows a request by a second, never hangs it.
      connect_timeout: 1, read_timeout: 1, write_timeout: 1,
      pool: { size: threads, timeout: 1 },
      expires_in: DEFAULT_EXPIRES_IN,
      error_handler: ERROR_HANDLER
    }
  end
end
