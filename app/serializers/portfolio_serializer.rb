# Representación JSON de un portfolio: posición actual valorizada y distribución objetivo.
class PortfolioSerializer
  def initialize(portfolio)
    @portfolio = portfolio
  end

  def as_json(*)
    {
      id: @portfolio.id,
      name: @portfolio.name,
      total_value: total_value,
      holdings: holdings.map { |holding| serialize_holding(holding) },
      allocations: allocations.map { |allocation| serialize_allocation(allocation) }
    }
  end

  private

  def holdings
    @portfolio.holdings.includes(stock: :latest_price).sort_by { |holding| holding.stock.symbol }
  end

  def allocations
    @portfolio.allocations.includes(:stock).sort_by { |allocation| allocation.stock.symbol }
  end

  # Si alguna acción no tiene precio el valor total no se puede calcular; en vez de
  # fallar se informa como null, para que el detalle del portfolio siga siendo visible.
  def total_value
    @portfolio.total_value
  rescue Portfolio::MissingPriceError
    nil
  end

  def serialize_holding(holding)
    price = holding.stock.current_price
    {
      symbol: holding.stock.symbol,
      shares: holding.shares,
      current_price: price,
      market_value: price && holding.shares * price
    }
  end

  def serialize_allocation(allocation)
    { symbol: allocation.stock.symbol, weight: allocation.weight }
  end
end
