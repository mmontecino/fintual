# Representación JSON de una acción.
# Los decimales se serializan como string (comportamiento por defecto de Rails para
# BigDecimal) para que el cliente no pierda precisión al parsear el JSON.
class StockSerializer
  def initialize(stock)
    @stock = stock
  end

  def as_json(*)
    {
      symbol: @stock.symbol,
      name: @stock.name,
      current_price: @stock.current_price,
      price_recorded_at: @stock.latest_price&.recorded_at
    }
  end
end
