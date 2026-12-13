# The nightly demo reset (BR-064): deletes every row of every table of the app, visitors' own accounts too, then
# loads db/seeds.rb again. Run by `bin/rails demo:reset`, which a GitHub Actions schedule calls every night
# (.github/workflows/demo-reset.yml).
#
# One transaction. In PostgreSQL, TRUNCATE is transactional: if the seeds fail half way, everything rolls back and
# the old data stays. The site is never left empty until the next night. (In MySQL, TRUNCATE commits by itself.)
#
# Database only: no job is enqueued, no email is sent, Rails.cache is not touched. The runner cannot reach Render's
# Key Value (its ipAllowList is empty), so a Redis call would fail there. The CI job "test" runs this with Redis
# out of reach to keep it so.
class DemoReset
  class Refused < StandardError; end

  # Rails' own bookkeeping tables: emptied, the database would look unmigrated.
  KEPT_TABLES = %w[schema_migrations ar_internal_metadata].freeze

  # What the reset did: the row count of every table before and after, for the workflow's log
  # ("users: 7 → 5, ..."), so the log alone shows that the reset ran. Numbers only: no email, no other data (BR-061).
  Result = Data.define(:counts) do
    def tables = counts.keys
    def to_s = counts.map { |table, (before, after)| "#{table}: #{before} → #{after}" }.join(", ")
  end

  def self.call(...) = new(...).call

  # env: Rails.env, given so the guard can be tested. seed: what loads the demo data again.
  def initialize(env: Rails.env, seed: -> { Rails.application.load_seed })
    @env = env
    @seed = seed
  end

  def call
    guard!
    connection = ActiveRecord::Base.connection
    tables = (connection.tables - KEPT_TABLES).sort
    counts = nil

    ActiveRecord::Base.transaction do
      before = tables.index_with { row_count(connection, it) }
      # No RESTART IDENTITY, on purpose: ids keep growing after the reset. A sign-in cookie holds a session id, so a
      # visitor's old cookie could otherwise match a session that someone else opens after the reset, and sign them
      # in as that person. No CASCADE: every table with a foreign key is in the same statement.
      connection.execute("TRUNCATE TABLE #{tables.map { connection.quote_table_name(it) }.join(', ')}")
      @seed.call
      counts = tables.index_with { [ before[it], row_count(connection, it) ] }
    end
    Result.new(counts:)
  end

  private

  # SELECT count(*) FROM "users", built with Arel: the table name is quoted by Arel, not put into a string by us.
  def row_count(connection, table)
    connection.select_value(Arel::Table.new(table).project(Arel.star.count)).to_i
  end

  # Production holds the public demo only when SEED_DEMO=1 (render.yaml, db/seeds.rb). Without it, this could be a
  # real database: refuse.
  def guard!
    return unless @env.to_s == "production" && ENV["SEED_DEMO"] != "1"

    raise Refused, "demo:reset deletes every row. In production it runs only with SEED_DEMO=1 (the demo database)."
  end
end
