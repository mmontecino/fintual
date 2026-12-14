# Atajo para leer la respuesta JSON en los specs de request
module JsonHelpers
  def json
    response.parsed_body
  end
end

RSpec.configure do |config|
  config.include JsonHelpers, type: :request
end
