require "rails_helper"

RSpec.describe "Stocks", type: :request do
  describe "GET /stocks" do
    it "lists stocks ordered by symbol with their current price" do
      create(:stock, symbol: "META", price: 500)
      create(:stock, symbol: "AAPL", price: "200.5")

      get "/stocks"

      expect(response).to have_http_status(:ok)
      expect(json.map { |s| [ s["symbol"], s["current_price"] ] }).to eq([ [ "AAPL", "200.5" ], [ "META", "500.0" ] ])
    end
  end

  describe "GET /stocks/:symbol" do
    it "finds the stock by symbol, case-insensitive" do
      create(:stock, symbol: "AAPL", price: 200)

      get "/stocks/aapl"

      expect(response).to have_http_status(:ok)
      expect(json).to include("symbol" => "AAPL", "current_price" => "200.0")
    end

    it "returns 404 for an unknown symbol" do
      get "/stocks/NOPE"

      expect(response).to have_http_status(:not_found)
      expect(json["errors"]).to eq([ "Stock not found" ])
    end
  end

  describe "POST /stocks" do
    it "creates a stock with an initial price" do
      post "/stocks", params: { stock: { symbol: "nvda", name: "NVIDIA", price: "120.25" } }, as: :json

      expect(response).to have_http_status(:created)
      expect(json).to include("symbol" => "NVDA", "name" => "NVIDIA", "current_price" => "120.25")
    end

    it "creates a stock without a price" do
      post "/stocks", params: { stock: { symbol: "NVDA" } }, as: :json

      expect(response).to have_http_status(:created)
      expect(json["current_price"]).to be_nil
    end

    it "returns 422 for a duplicated symbol" do
      create(:stock, symbol: "NVDA")

      post "/stocks", params: { stock: { symbol: "NVDA" } }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["errors"]).to include("Symbol has already been taken")
    end

    it "does not create the stock when the initial price is invalid" do
      expect {
        post "/stocks", params: { stock: { symbol: "NVDA", price: "-1" } }, as: :json
      }.not_to change(Stock, :count)

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 400 when the stock key is missing" do
      post "/stocks", params: { symbol: "NVDA" }, as: :json

      expect(response).to have_http_status(:bad_request)
    end
  end
end
