# Manejo centralizado de errores: todas las respuestas de error tienen la forma
#   { "errors": ["mensaje", ...] }
# para que el cliente de la API pueda tratarlas de manera uniforme.
class ApplicationController < ActionController::API
  # Se desactiva el envoltorio automático de parámetros de Rails: solo incluye los
  # atributos del modelo, por lo que un body sin la clave raíz (ej: "portfolio")
  # perdería en silencio holdings/allocations. Exigir la clave raíz es más explícito.
  wrap_parameters false

  rescue_from ActiveRecord::RecordNotFound do |error|
    render_errors [ "#{error.model || 'Record'} not found" ], status: :not_found
  end

  rescue_from ActionController::ParameterMissing do |error|
    render_errors [ error.message ], status: :bad_request
  end

  rescue_from ActiveRecord::RecordInvalid do |error|
    render_errors error.record.errors.full_messages, status: :unprocessable_content
  end

  # Errores de negocio del rebalanceo: la petición es válida pero el portfolio
  # no está en condiciones de ser rebalanceado (sin allocations o sin precios)
  rescue_from Portfolio::MissingPriceError, Portfolios::RebalanceService::Error do |error|
    render_errors [ error.message ], status: :unprocessable_content
  end

  private

  def render_errors(messages, status:)
    render json: { errors: Array(messages) }, status: status
  end
end
