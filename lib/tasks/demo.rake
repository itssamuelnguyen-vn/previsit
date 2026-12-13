namespace :demo do
  # BR-064. Every night from .github/workflows/demo-reset.yml; by hand there with "Run workflow". In development it is
  # the same as db:seed:replant, in one transaction.
  desc "Delete all data, visitors' accounts too, and load the demo seeds again (production: SEED_DEMO=1)"
  task reset: :environment do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = DemoReset.call
    # Row counts before → after, numbers only (BR-061), e.g. "users: 7 → 5, appointments: 9 → 5, ...".
    puts "demo:reset: #{result}"
    puts "demo:reset: #{result.tables.size} tables emptied and seeded again in " \
         "#{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(2)} s"
  end
end
