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
end
