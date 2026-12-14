# Habilita freeze_time / travel_to en los specs
RSpec.configure do |config|
  config.include ActiveSupport::Testing::TimeHelpers
end
