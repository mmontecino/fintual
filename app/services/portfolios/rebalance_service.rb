module Portfolios
  # Calcula qué acciones comprar y vender para que un portfolio quede alineado con
  # su distribución objetivo (allocations).
  #
  # Es un servicio de SOLO LECTURA: no modifica holdings ni ejecuta órdenes. Devuelve
  # una propuesta (Result) para que otra parte del sistema decida si ejecutarla.
  #
  # Algoritmo:
  #   1. Se valoriza la posición actual: total = Σ (acciones × precio actual).
  #   2. Se consideran TODAS las acciones involucradas: las que se tienen (holdings)
  #      y las que se quieren tener (allocations).
  #   3. Para cada acción:
  #        valor objetivo    = total × peso   (peso 0 si no está en allocations)
  #        acciones objetivo = valor objetivo / precio, truncado a 6 decimales
  #        diferencia        = acciones objetivo − acciones actuales
  #      diferencia > 0 => comprar, diferencia < 0 => vender, 0 => nada que hacer.
  #   4. Las ventas se listan primero, porque son las que liberan el dinero para comprar.
  #
  # Supuestos:
  #   - Se permiten acciones fraccionarias (6 decimales, igual que en Holding).
  #   - El rebalanceo es "autofinanciado": no entra ni sale dinero, solo se redistribuye
  #     el valor actual. Al truncar (en vez de redondear) las acciones objetivo, la suma
  #     de lo que se compra nunca supera lo que se obtiene vendiendo; el posible
  #     remanente (fracciones de centavo) queda como caja.
  #   - Se usa BigDecimal en todos los cálculos para no perder precisión.
  class RebalanceService
    SHARES_SCALE = 6
    WEIGHT_SCALE = 6
    AMOUNT_SCALE = 2

    class Error < StandardError; end
    # Sin distribución objetivo no hay contra qué rebalancear
    class MissingAllocationError < Error; end
    # Los pesos no suman 1. Portfolio lo valida al guardar, pero una Allocation creada
    # directamente (sin pasar por el portfolio) se salta esa validación; sin esta
    # protección se propondría comprar más de lo que se vende.
    class InvalidAllocationError < Error; end

    # Una orden sugerida para una acción.
    #   action: :buy o :sell
    #   shares / amount: siempre positivos; el sentido lo da action
    Order = Data.define(
      :symbol, :action, :shares, :amount, :price,
      :current_shares, :target_shares, :current_weight, :target_weight
    ) do
      def buy? = action == :buy
      def sell? = action == :sell
    end

    # Resultado del rebalanceo: valor total del portfolio y órdenes a ejecutar.
    Result = Data.define(:portfolio, :total_value, :orders) do
      def balanced? = orders.empty?
      def buys = orders.select(&:buy?)
      def sells = orders.select(&:sell?)
    end

    def self.call(portfolio)
      new(portfolio).call
    end

    def initialize(portfolio)
      @portfolio = portfolio
    end

    def call
      raise MissingAllocationError, "portfolio #{@portfolio.id} has no allocations" if allocations.empty?
      ensure_weights_sum_to_one!

      total = total_value
      orders = stocks.filter_map { |stock| build_order(stock, total) }

      Result.new(portfolio: @portfolio, total_value: total, orders: sort(orders))
    end

    private

    # Holdings y allocations se cargan una sola vez, precargando el último precio de
    # cada acción para no hacer una consulta por cada una (N+1).
    def holdings
      @holdings ||= @portfolio.holdings.includes(stock: :latest_price).index_by(&:stock_id)
    end

    def allocations
      @allocations ||= @portfolio.allocations.includes(stock: :latest_price).index_by(&:stock_id)
    end

    # Unión de las acciones que se tienen y las que se quieren tener
    def stocks
      (holdings.values.map(&:stock) + allocations.values.map(&:stock)).uniq(&:id)
    end

    def total_value
      holdings.values.sum(BigDecimal("0"), &:market_value)
    end

    def ensure_weights_sum_to_one!
      total_weight = allocations.values.sum(BigDecimal("0"), &:weight)
      return if (total_weight - 1).abs <= Portfolio::WEIGHT_SUM_TOLERANCE

      raise InvalidAllocationError, "allocation weights must sum to 1 (got #{total_weight.to_s('F')})"
    end

    def price_of(stock)
      stock.current_price or
        raise Portfolio::MissingPriceError, "#{stock.symbol} has no price available"
    end

    def build_order(stock, total)
      price = price_of(stock)
      current_shares = holdings[stock.id]&.shares || BigDecimal("0")
      target_weight = allocations[stock.id]&.weight || BigDecimal("0")

      target_shares = (total * target_weight / price).round(SHARES_SCALE, BigDecimal::ROUND_DOWN)
      delta = target_shares - current_shares
      return if delta.zero?

      Order.new(
        symbol: stock.symbol,
        action: delta.positive? ? :buy : :sell,
        shares: delta.abs,
        amount: (delta.abs * price).round(AMOUNT_SCALE),
        price: price,
        current_shares: current_shares,
        target_shares: target_shares,
        current_weight: weight_of(current_shares * price, total),
        target_weight: target_weight
      )
    end

    def weight_of(value, total)
      return BigDecimal("0") if total.zero?

      (value / total).round(WEIGHT_SCALE)
    end

    # Ventas primero (liberan caja), luego compras; dentro de cada grupo por símbolo
    def sort(orders)
      orders.sort_by { |order| [ order.sell? ? 0 : 1, order.symbol ] }
    end
  end
end
