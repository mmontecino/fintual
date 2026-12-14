require "rails_helper"

RSpec.describe Portfolio, type: :model do
  let(:meta) { create(:stock, symbol: "META", price: 500) }
  let(:aapl) { create(:stock, symbol: "AAPL", price: 200) }

  describe "associations" do
    it { is_expected.to have_many(:holdings).dependent(:destroy) }
    it { is_expected.to have_many(:allocations).dependent(:destroy) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:name) }

    describe "allocation weights" do
      def build_with_weights(*weights)
        stocks = weights.map { create(:stock) }
        build(:portfolio, allocations_attributes: stocks.zip(weights).map { |s, w| { stock: s, weight: w } })
      end

      it "is valid without allocations" do
        expect(build(:portfolio)).to be_valid
      end

      it "is valid when weights sum to 1" do
        expect(build_with_weights("0.4", "0.6")).to be_valid
      end

      it "tolerates rounding on weights that can't be exact (three thirds)" do
        expect(build_with_weights("0.333333", "0.333333", "0.333333")).to be_valid
      end

      it "is invalid when weights sum to less than 1" do
        portfolio = build_with_weights("0.4", "0.5")

        expect(portfolio).not_to be_valid
        expect(portfolio.errors[:allocations]).to include("weights must sum to 1 (got 0.9)")
      end

      it "is invalid when weights sum to more than 1" do
        expect(build_with_weights("0.5", "0.6")).not_to be_valid
      end

      it "ignores allocations marked for destruction" do
        portfolio = create(:portfolio, allocations_attributes: [ { stock: meta, weight: "0.4" }, { stock: aapl, weight: "0.6" } ])
        to_remove = portfolio.allocations.find_by(stock: meta)

        portfolio.update(allocations_attributes: [ { id: to_remove.id, _destroy: true } ])

        expect(portfolio.errors[:allocations]).to include(/must sum to 1/)
      end
    end

    describe "duplicated stocks" do
      it "rejects the same stock twice in allocations" do
        portfolio = build(:portfolio, allocations_attributes: [ { stock: meta, weight: "0.5" }, { stock: meta, weight: "0.5" } ])

        expect(portfolio).not_to be_valid
        expect(portfolio.errors[:allocations]).to include("contain duplicated stocks")
      end

      it "rejects the same stock twice in holdings" do
        portfolio = build(:portfolio, holdings_attributes: [ { stock: meta, shares: 1 }, { stock: meta, shares: 2 } ])

        expect(portfolio).not_to be_valid
        expect(portfolio.errors[:holdings]).to include("contain duplicated stocks")
      end
    end
  end

  describe "nested creation" do
    it "creates the portfolio with its holdings and allocations" do
      portfolio = described_class.create!(
        name: "Tech",
        holdings_attributes: [ { stock: meta, shares: 2 }, { stock: aapl, shares: 5 } ],
        allocations_attributes: [ { stock: meta, weight: "0.4" }, { stock: aapl, weight: "0.6" } ]
      )

      expect(portfolio.holdings.count).to eq(2)
      expect(portfolio.allocations.count).to eq(2)
    end
  end

  describe "#total_value" do
    it "is zero for a portfolio without holdings" do
      expect(create(:portfolio).total_value).to eq(0)
    end

    it "sums shares × current price of every holding" do
      portfolio = create(:portfolio)
      create(:holding, portfolio: portfolio, stock: meta, shares: 2)   # 2 × 500 = 1000
      create(:holding, portfolio: portfolio, stock: aapl, shares: "2.5") # 2.5 × 200 = 500

      expect(portfolio.total_value).to eq(BigDecimal("1500"))
    end

    it "uses the latest price of each stock" do
      portfolio = create(:portfolio)
      create(:holding, portfolio: portfolio, stock: meta, shares: 1)
      create(:stock_price, stock: meta, price: 600, recorded_at: 1.minute.from_now)

      expect(portfolio.total_value).to eq(BigDecimal("600"))
    end

    it "raises when a held stock has no price" do
      portfolio = create(:portfolio)
      create(:holding, portfolio: portfolio, stock: create(:stock, symbol: "NOPE"), shares: 1)

      expect { portfolio.total_value }.to raise_error(Portfolio::MissingPriceError)
    end
  end

  describe "#update_allocations!" do
    let!(:googl) { create(:stock, symbol: "GOOGL", price: 150) }
    let(:portfolio) do
      create(:portfolio, allocations_attributes: [ { stock: meta, weight: "0.4" }, { stock: aapl, weight: "0.6" } ])
    end

    def weights
      portfolio.allocations.reload.includes(:stock).to_h { |a| [ a.stock.symbol, a.weight ] }
    end

    it "updates existing weights and adds new stocks" do
      portfolio.update_allocations!("META" => "0.3", "AAPL" => "0.5", "GOOGL" => "0.2")

      expect(weights).to eq("META" => BigDecimal("0.3"), "AAPL" => BigDecimal("0.5"), "GOOGL" => BigDecimal("0.2"))
    end

    it "keeps the same allocation records for stocks that stay in the target" do
      meta_allocation_id = portfolio.allocations.find_by!(stock: meta).id

      portfolio.update_allocations!("META" => "0.5", "AAPL" => "0.5")

      expect(portfolio.allocations.find_by!(stock: meta).id).to eq(meta_allocation_id)
    end

    it "removes stocks that are not in the new target" do
      portfolio.update_allocations!("AAPL" => "0.5", "GOOGL" => "0.5")

      expect(weights.keys).to contain_exactly("AAPL", "GOOGL")
    end

    it "accepts lowercase and symbol keys" do
      portfolio.update_allocations!(meta: "0.5", "aapl " => "0.5")

      expect(weights).to eq("META" => BigDecimal("0.5"), "AAPL" => BigDecimal("0.5"))
    end

    it "returns the portfolio" do
      expect(portfolio.update_allocations!("META" => 1)).to eq(portfolio)
    end

    it "changes nothing when the weights do not sum to 1" do
      expect {
        portfolio.update_allocations!("META" => "0.3", "AAPL" => "0.5")
      }.to raise_error(ActiveRecord::RecordInvalid, /must sum to 1 \(got 0.8\)/)

      expect(weights).to eq("META" => BigDecimal("0.4"), "AAPL" => BigDecimal("0.6"))
    end

    it "changes nothing when a symbol does not exist" do
      expect {
        portfolio.update_allocations!("META" => "0.5", "NOPE" => "0.5")
      }.to raise_error(Portfolio::UnknownStockError, "Unknown stock symbols: NOPE")

      expect(weights).to eq("META" => BigDecimal("0.4"), "AAPL" => BigDecimal("0.6"))
    end

    it "is used by the rebalance afterwards" do
      create(:holding, portfolio: portfolio, stock: meta, shares: 6)  # 3000
      create(:holding, portfolio: portfolio, stock: aapl, shares: 5)  # 1000

      portfolio.update_allocations!("META" => "0.3", "AAPL" => "0.5", "GOOGL" => "0.2")

      orders = portfolio.rebalance.orders.to_h { |o| [ o.symbol, [ o.action, o.shares ] ] }
      expect(orders).to eq(
        "META" => [ :sell, BigDecimal("3.6") ],   # objetivo 1200 / 500 = 2.4
        "AAPL" => [ :buy, BigDecimal("5") ],      # objetivo 2000 / 200 = 10
        "GOOGL" => [ :buy, BigDecimal("5.333333") ] # objetivo 800 / 150 = 5.333333 (truncado)
      )
    end
  end
end
