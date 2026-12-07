# travel / travel_to / freeze_time in specs (for example, to expire a token).
RSpec.configure do |config|
  config.include ActiveSupport::Testing::TimeHelpers
end
