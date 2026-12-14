require "rails_helper"

RSpec.describe Stock, type: :model do
  describe "associations" do
    it { is_expected.to have_many(:stock_prices).dependent(:destroy) }
  end

  describe "validations" do
    subject { build(:stock) }

    it { is_expected.to validate_presence_of(:symbol) }

    it "rejects a duplicated symbol regardless of case" do
      create(:stock, symbol: "AAPL")

      expect(build(:stock, symbol: "aapl")).not_to be_valid
    end
  end

  describe "symbol normalization" do
    it "stores the symbol stripped and upcased" do
      expect(create(:stock, symbol: " meta ").symbol).to eq("META")
    end
  end

  describe "#current_price" do
    let(:stock) { create(:stock) }

    it "returns nil when the stock has no prices" do
      expect(stock.current_price).to be_nil
    end

    it "returns the most recently recorded price" do
      create(:stock_price, stock: stock, price: 90, recorded_at: 2.days.ago)
      create(:stock_price, stock: stock, price: 110, recorded_at: 1.hour.ago)
      create(:stock_price, stock: stock, price: 100, recorded_at: 1.day.ago)

      expect(stock.reload.current_price).to eq(BigDecimal("110"))
    end

    it "returns a BigDecimal to keep monetary precision" do
      create(:stock_price, stock: stock, price: "123.456789")

      expect(stock.reload.current_price).to be_a(BigDecimal).and eq(BigDecimal("123.456789"))
    end

    it "works with the latest price preloaded" do
      create(:stock_price, stock: stock, price: 90, recorded_at: 2.days.ago)
      create(:stock_price, stock: stock, price: 110, recorded_at: 1.hour.ago)

      preloaded = Stock.includes(:latest_price).find(stock.id)

      expect(preloaded.current_price).to eq(BigDecimal("110"))
    end
  end
end
