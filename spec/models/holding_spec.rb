require "rails_helper"

RSpec.describe Holding, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:portfolio) }
    it { is_expected.to belong_to(:stock) }
  end

  describe "validations" do
    subject { build(:holding) }

    it { is_expected.to validate_presence_of(:shares) }
    it { is_expected.to validate_numericality_of(:shares).is_greater_than(0) }
    it { is_expected.to validate_uniqueness_of(:stock_id).scoped_to(:portfolio_id) }

    it "accepts fractional shares" do
      expect(build(:holding, shares: "0.123456")).to be_valid
    end
  end

  describe "#market_value" do
    it "multiplies shares by the stock current price" do
      holding = build(:holding, shares: "2.5", stock: create(:stock, price: "100.10"))

      expect(holding.market_value).to eq(BigDecimal("250.25"))
    end

    it "raises when the stock has no price" do
      holding = build(:holding, stock: create(:stock, symbol: "NOPE"))

      expect { holding.market_value }.to raise_error(Portfolio::MissingPriceError, /NOPE/)
    end
  end
end
