require "rails_helper"

RSpec.describe "Stock prices", type: :request do
  let!(:stock) { create(:stock, symbol: "AAPL") }

  describe "POST /stocks/:symbol/prices" do
    it "records a new price that becomes the current price" do
      create(:stock_price, stock: stock, price: 100, recorded_at: 1.day.ago)

      post "/stocks/AAPL/prices", params: { price: { price: "210.75" } }, as: :json

      expect(response).to have_http_status(:created)
      expect(json).to include("symbol" => "AAPL", "price" => "210.75")
      expect(stock.reload.current_price).to eq(BigDecimal("210.75"))
    end

    it "accepts an explicit recorded_at" do
      post "/stocks/AAPL/prices", params: { price: { price: 99, recorded_at: "2026-01-02T10:00:00Z" } }, as: :json

      expect(Time.zone.parse(json["recorded_at"])).to eq(Time.zone.parse("2026-01-02T10:00:00Z"))
    end

    it "returns 422 for a non-positive price" do
      post "/stocks/AAPL/prices", params: { price: { price: 0 } }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["errors"]).to include("Price must be greater than 0")
    end

    it "returns 404 for an unknown stock" do
      post "/stocks/NOPE/prices", params: { price: { price: 1 } }, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /stocks/:symbol/prices" do
    it "lists the price history, newest first" do
      create(:stock_price, stock: stock, price: 1, recorded_at: 2.days.ago)
      create(:stock_price, stock: stock, price: 2, recorded_at: 1.day.ago)

      get "/stocks/AAPL/prices"

      expect(json.map { |p| p["price"] }).to eq(%w[2.0 1.0])
    end
  end
end
