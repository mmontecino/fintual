# Representación JSON del resultado de Portfolios::RebalanceService.
class RebalanceSerializer
  def initialize(result)
    @result = result
  end

  def as_json(*)
    {
      portfolio_id: @result.portfolio.id,
      total_value: @result.total_value,
      balanced: @result.balanced?,
      orders: @result.orders.map { |order| serialize_order(order) }
    }
  end

  private

  def serialize_order(order)
    {
      symbol: order.symbol,
      action: order.action,
      shares: order.shares,
      amount: order.amount,
      price: order.price,
      current_shares: order.current_shares,
      target_shares: order.target_shares,
      current_weight: order.current_weight,
      target_weight: order.target_weight
    }
  end
end
