require "rails_helper"

RSpec.describe Portfolios::RebalanceService do
  subject(:result) { described_class.call(portfolio) }

  let(:portfolio) { create(:portfolio) }
  let(:meta) { create(:stock, symbol: "META", price: 500) }
  let(:aapl) { create(:stock, symbol: "AAPL", price: 200) }

  # Helpers para armar el escenario de forma legible
  def hold(stock, shares)
    create(:holding, portfolio: portfolio, stock: stock, shares: shares)
  end

  def allocate(stock, weight)
    create(:allocation, portfolio: portfolio, stock: stock, weight: weight)
  end

  def order_for(symbol)
    result.orders.find { |order| order.symbol == symbol }
  end

  describe "the example from the problem statement (40% META / 60% AAPL)" do
    # Posición actual: META 6 × 500 = 3000 (75%), AAPL 5 × 200 = 1000 (25%). Total 4000.
    # Objetivo:        META 40% = 1600 => 3.2 acciones; AAPL 60% = 2400 => 12 acciones.
    before do
      hold(meta, 6)
      hold(aapl, 5)
      allocate(meta, "0.4")
      allocate(aapl, "0.6")
    end

    it "reports the portfolio total value" do
      expect(result.total_value).to eq(BigDecimal("4000"))
    end

    it "sells the overweight stock" do
      expect(order_for("META")).to have_attributes(
        action: :sell,
        shares: BigDecimal("2.8"),
        amount: BigDecimal("1400"),
        price: BigDecimal("500"),
        current_shares: BigDecimal("6"),
        target_shares: BigDecimal("3.2"),
        current_weight: BigDecimal("0.75"),
        target_weight: BigDecimal("0.4")
      )
    end

    it "buys the underweight stock" do
      expect(order_for("AAPL")).to have_attributes(
        action: :buy,
        shares: BigDecimal("7"),
        amount: BigDecimal("1400"),
        current_weight: BigDecimal("0.25"),
        target_weight: BigDecimal("0.6")
      )
    end

    it "lists sells before buys" do
      expect(result.orders.map(&:action)).to eq(%i[sell buy])
    end

    it "is self-funded: what is bought equals what is sold" do
      expect(result.buys.sum(&:amount)).to eq(result.sells.sum(&:amount))
    end

    it "does not modify the portfolio holdings" do
      expect { result }.not_to change { portfolio.holdings.reload.map(&:shares) }
    end
  end

  context "when the portfolio is already balanced" do
    before do
      hold(meta, 4)  # 2000 => 50%
      hold(aapl, 10) # 2000 => 50%
      allocate(meta, "0.5")
      allocate(aapl, "0.5")
    end

    it "returns no orders" do
      expect(result.orders).to be_empty
      expect(result).to be_balanced
    end
  end

  context "when a held stock is not in the allocation" do
    let(:tsla) { create(:stock, symbol: "TSLA", price: 333) }

    before do
      hold(meta, 2)
      hold(tsla, "1.5")
      allocate(meta, 1)
    end

    it "sells the whole position" do
      expect(order_for("TSLA")).to have_attributes(
        action: :sell, shares: BigDecimal("1.5"), target_shares: 0, target_weight: 0
      )
    end
  end

  context "when an allocated stock is not held yet" do
    before do
      hold(meta, 4) # 2000
      allocate(meta, "0.5")
      allocate(aapl, "0.5")
    end

    it "buys it from scratch" do
      expect(order_for("AAPL")).to have_attributes(
        action: :buy, shares: BigDecimal("5"), amount: BigDecimal("1000"), current_shares: 0, current_weight: 0
      )
    end
  end

  context "when target shares are not exact" do
    # Total = 142.857142 × 7 = 999.999994, repartido en tercios (0.333333) a precio 7:
    #   999.999994 × 0.333333 / 7 = 47.6189992380... => truncado a 47.618999
    let(:stocks) { Array.new(3) { |i| create(:stock, symbol: "S#{i}", price: 7) } }

    before do
      hold(stocks[0], "142.857142") # ~1000 todo en la primera acción
      stocks.each { |stock| allocate(stock, "0.333333") }
    end

    it "truncates target shares to 6 decimals" do
      expect(result.orders.map(&:target_shares)).to all(eq(BigDecimal("47.618999")))
    end

    it "never buys more than what is sold" do
      bought = result.buys.sum { |order| order.shares * order.price }
      sold = result.sells.sum { |order| order.shares * order.price }

      expect(bought).to be <= sold
    end
  end

  context "when the portfolio has no holdings" do
    before { allocate(meta, 1) }

    it "has nothing to rebalance" do
      expect(result.total_value).to eq(0)
      expect(result).to be_balanced
    end
  end

  it "uses the latest available price" do
    hold(meta, 2)
    hold(aapl, 5)
    allocate(meta, "0.5")
    allocate(aapl, "0.5")
    create(:stock_price, stock: meta, price: 750, recorded_at: 1.minute.from_now) # META 1500, AAPL 1000

    expect(result.total_value).to eq(BigDecimal("2500"))
    expect(order_for("META")).to have_attributes(action: :sell, price: BigDecimal("750"))
  end

  describe "errors" do
    it "raises when the portfolio has no allocations" do
      hold(meta, 1)

      expect { result }.to raise_error(described_class::MissingAllocationError)
    end

    it "raises when the weights do not sum to 1 (allocation created bypassing the portfolio)" do
      hold(meta, 1)
      allocate(meta, 1)
      allocate(aapl, "0.1") # Allocation creada directamente: no pasa por la validación de Portfolio

      expect { result }.to raise_error(described_class::InvalidAllocationError, "allocation weights must sum to 1 (got 1.1)")
    end

    it "raises when an allocated stock has no price" do
      hold(meta, 1)
      allocate(create(:stock, symbol: "NOPE"), 1)

      expect { result }.to raise_error(Portfolio::MissingPriceError, /NOPE/)
    end
  end

  it "is reachable from Portfolio#rebalance" do
    hold(meta, 1)
    allocate(meta, 1)

    expect(portfolio.rebalance).to be_a(described_class::Result).and be_balanced
  end
end
