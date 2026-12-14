# Una acción transable (ej: META, AAPL).
#
# Los precios viven en StockPrice como historial; el precio "actual" es simplemente
# el último registrado. Así se cumple el requisito de un método current_price que
# entrega el último precio disponible, sin perder la trazabilidad de precios pasados.
class Stock < ApplicationRecord
  has_many :stock_prices, dependent: :destroy

  # Asociación al último precio. Se define como has_one para poder precargarla
  # (includes(:latest_price)) y evitar N+1 al calcular el valor de un portfolio.
  has_one :latest_price, -> { order(recorded_at: :desc, id: :desc) }, class_name: "StockPrice"

  # Los tickers se guardan siempre en mayúsculas y sin espacios: "aapl " => "AAPL"
  normalizes :symbol, with: ->(symbol) { symbol.strip.upcase }

  validates :symbol, presence: true, uniqueness: true

  # Último precio disponible (BigDecimal), o nil si la acción aún no tiene precios.
  def current_price
    latest_price&.price
  end
end
