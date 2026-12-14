# Permite usar create/build directamente en los specs (sin el prefijo FactoryBot.)
RSpec.configure do |config|
  config.include FactoryBot::Syntax::Methods
end
