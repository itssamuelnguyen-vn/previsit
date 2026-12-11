# The test cache is a memory store (config/environments/test.rb) so rate limits can be tested. It is the store
# rate_limit uses (the controllers' cache_store is Rails.cache). Cleared before every example, so a count made by
# one spec never limits another one.
RSpec.configure do |config|
  config.before { Rails.cache.clear }
end
