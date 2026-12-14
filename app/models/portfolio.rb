# Un portfolio de inversión.
#
# Tiene dos colecciones de acciones que conviene no confundir:
#   - holdings:    lo que el portfolio TIENE hoy (cantidad de acciones por Stock)
#   - allocations: lo que el portfolio QUIERE tener (fracción del valor total por Stock)
#
# El rebalanceo (Portfolios::RebalanceService, vía #rebalance) compara ambas para decidir qué comprar
# y qué vender. Este modelo solo se encarga de la consistencia de los datos y de
# valorizar la posición actual.
class Portfolio < ApplicationRecord
  # Margen permitido al validar que los pesos sumen 100%. Es necesario porque hay
  # distribuciones que no se pueden escribir exactas con 6 decimales
  # (ej: tres tercios = 0.333333 * 3 = 0.999999).
  WEIGHT_SUM_TOLERANCE = BigDecimal("0.0001")

  # Se lanza al valorizar el portfolio si alguna acción no tiene precio: sin precio
  # no hay forma de saber cuánto vale la posición ni cuánto comprar o vender.
  class MissingPriceError < StandardError; end

  # Se lanza al definir una distribución que referencia acciones inexistentes
  class UnknownStockError < StandardError; end

  has_many :holdings, dependent: :destroy
  has_many :allocations, dependent: :destroy

  # Permite crear el portfolio con sus posiciones y distribución en una sola
  # operación (se usará desde la API). allow_destroy permite quitar elementos con _destroy.
  accepts_nested_attributes_for :holdings, :allocations, allow_destroy: true

  validates :name, presence: true
  validate :allocation_weights_sum_to_one
  validate :no_duplicated_stocks

  # Valor de mercado de la posición actual: suma de (acciones × precio actual).
  # Se precargan los últimos precios para no hacer una consulta por cada acción.
  def total_value
    holdings.includes(stock: :latest_price).sum(&:market_value)
  end

  # Atajo para obtener la propuesta de rebalanceo desde el propio portfolio.
  # La lógica vive en Portfolios::RebalanceService para mantener el modelo liviano.
  def rebalance
    Portfolios::RebalanceService.call(self)
  end

  # Reemplaza la distribución objetivo completa a partir de un hash símbolo => peso:
  #
  #   portfolio.update_allocations!("META" => "0.3", "AAPL" => "0.5", "GOOGL" => "0.2")
  #
  # - Las acciones que ya estaban asignadas actualizan su peso.
  # - Las nuevas se agregan.
  # - Las que no vienen en el hash salen del objetivo (quedan con peso 0 => el
  #   rebalanceo propondrá venderlas si se tienen).
  #
  # Se reemplaza la distribución entera (en vez de agregar de a una) porque los pesos
  # solo tienen sentido en conjunto: deben sumar 1. Todo ocurre en una sola operación,
  # así que si algo es inválido (símbolo inexistente, pesos que no suman 1) no se
  # modifica nada y se lanza una excepción.
  def update_allocations!(targets)
    targets = targets.to_h.transform_keys { |symbol| symbol.to_s.strip.upcase }
    stocks = Stock.where(symbol: targets.keys).index_by(&:symbol)

    unknown = targets.keys - stocks.keys
    raise UnknownStockError, "Unknown stock symbols: #{unknown.join(', ')}" if unknown.any?

    current = allocations.index_by(&:stock_id)
    target_stock_ids = stocks.values.map(&:id)

    upserts = targets.map do |symbol, weight|
      stock = stocks.fetch(symbol)
      { id: current[stock.id]&.id, stock_id: stock.id, weight: weight }.compact
    end
    removals = current.except(*target_stock_ids).values.map { |allocation| { id: allocation.id, _destroy: true } }

    update!(allocations_attributes: upserts + removals)
    self
  end

  private

  # La validación trabaja sobre las colecciones en memoria (no en la base),
  # para cubrir también los registros nuevos que vienen por nested attributes.
  def active(collection)
    collection.reject(&:marked_for_destruction?)
  end

  # Si se define una distribución objetivo, debe cubrir el 100% del portfolio.
  # Un portfolio sin allocations es válido (aún no tiene objetivo definido).
  def allocation_weights_sum_to_one
    weights = active(allocations).map(&:weight)
    return if weights.empty? || weights.any?(&:nil?)

    total = weights.sum
    return if (total - 1).abs <= WEIGHT_SUM_TOLERANCE

    errors.add(:allocations, "weights must sum to 1 (got #{total.to_s('F')})")
  end

  # Cada acción puede aparecer una sola vez en holdings y una sola vez en allocations.
  # El índice único de la base también lo garantiza, pero así el error es legible.
  def no_duplicated_stocks
    { holdings: holdings, allocations: allocations }.each do |name, collection|
      stock_ids = active(collection).map(&:stock_id).compact
      duplicated = stock_ids.tally.select { |_, count| count > 1 }.keys
      errors.add(name, "contain duplicated stocks") if duplicated.any?
    end
  end
end
