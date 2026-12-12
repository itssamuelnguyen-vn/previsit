# This configuration file will be evaluated by Puma. The top-level methods that
# are invoked here are part of Puma's configuration DSL. For more information
# about methods provided by the DSL, see https://puma.io/puma/Puma/DSL.html.
#
# Puma starts a configurable number of processes (workers) and each process
# serves each request in a thread from an internal thread pool.
#
# You can control the number of workers using ENV["WEB_CONCURRENCY"]. You
# should only set this value when you want to run 2 or more workers. The
# default is already 1. You can set it to `auto` to automatically start a worker
# for each available processor.
#
# The ideal number of threads per worker depends both on how much time the
# application spends waiting for IO operations and on how much you wish to
# prioritize throughput over latency.
#
# As a rule of thumb, increasing the number of threads will increase how much
# traffic a given process can handle (throughput), but due to CRuby's
# Global VM Lock (GVL) it has diminishing returns and will degrade the
# response time (latency) of the application.
#
# The default is set to 3 threads as it's deemed a decent compromise between
# throughput and latency for the average Rails application.
#
# Any libraries that use a connection pool or another resource pool should
# be configured to provide at least as many connections as the number of
# threads. This includes Active Record's `pool` parameter in `database.yml`.
threads_count = ENV.fetch("RAILS_MAX_THREADS", 3)
threads threads_count, threads_count

# Specifies the `port` that Puma will listen on to receive requests; default is 3000.
port ENV.fetch("PORT", 3000)

# Allow puma to be restarted by `bin/rails restart` command.
plugin :tmp_restart

# Specify the PID file. Defaults to tmp/pids/server.pid in development.
# In other environments, only set the PID file if requested.
pidfile ENV["PIDFILE"] if ENV["PIDFILE"]

# Sidekiq inside this process (ADR-0008), on hosts with no worker process of their own (Render Free): turned on
# with SIDEKIQ_EMBED=1. Development keeps its own Sidekiq process (Procfile.dev). Puma must run in single mode, one
# process with no workers: after_booted runs in that process, which serves requests too, and with workers it would
# run in the parent, which serves nothing. Sidekiq's advice: Puma threads + Sidekiq threads at most 5.
if ENV["SIDEKIQ_EMBED"] == "1"
  # Single mode on purpose, whatever the host sets. Puma takes WEB_CONCURRENCY as its number of workers, and 1 is
  # cluster mode with one worker, not single mode: on Render, Sidekiq then ran in the master while requests ran in
  # the worker. More than 1 is refused loudly: someone wants more processes, and this setup cannot give them.
  raise "SIDEKIQ_EMBED=1 needs Puma in single mode: WEB_CONCURRENCY must be unset, 0 or 1" if Integer(ENV.fetch("WEB_CONCURRENCY", "").presence || 0) > 1

  workers 0

  # Stopping must end within Render's shutdown delay: SIGTERM, then SIGKILL 30 s later (Render's default; the Free
  # plan cannot change it, see render.yaml). Budget: Puma gives open requests 5 s, then Sidekiq's running jobs get 15 s; the
  # join's 20 s also covers Sidekiq putting unfinished jobs back in Redis. At most 25 s. A job cut off here, or one
  # lost with Redis, is picked up by VisitSummary.requeue_stale! at the next boot (BR-052, ADR-0008).
  force_shutdown_after 5
  sidekiq_timeout = 15
  stop_join_timeout = 20

  sidekiq = nil

  after_booted do
    sidekiq = Sidekiq.configure_embed do |config|
      config.queues = %w[default] # every job and deliver_later use Active Job's default queue
      config.concurrency = Integer(ENV.fetch("SIDEKIQ_CONCURRENCY", 1))
      config[:timeout] = sidekiq_timeout
    end
    sidekiq.run

    # BR-052: a restart may have lost the jobs waiting in Redis (Key Value Free keeps no data). The doctor's Retry
    # stays; this only saves the doctor the click. A failure here must not stop the web server.
    Rails.application.executor.wrap do
      Rails.logger.info("VisitSummary.requeue_stale!: #{VisitSummary.requeue_stale!} enqueued again at boot")
    rescue ActiveRecord::ActiveRecordError, RedisClient::Error => error
      Rails.logger.warn("VisitSummary.requeue_stale! failed at boot (#{error.class})")
    end
  end

  # Waits for the running jobs (up to sidekiq_timeout) and puts back the unfinished ones. In single mode Puma runs
  # this hook inside its signal trap, where Ruby forbids Mutex#synchronize (ThreadError "can't be called from trap
  # context"), and Sidekiq's stop and the logger take locks: so the work runs in a thread of its own. The inner
  # join has a time limit: a stop that hangs is logged and left behind, and the process exits before SIGKILL.
  after_stopped do
    Thread.new do
      stopper = Thread.new { sidekiq&.stop }
      next if stopper.join(stop_join_timeout)

      Rails.logger.warn("Sidekiq did not stop within #{stop_join_timeout} s; exiting anyway (requeue_stale! recovers lost summaries at boot)")
    end.join
  end
end
