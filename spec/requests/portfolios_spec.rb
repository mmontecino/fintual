require "rails_helper"

RSpec.describe "Portfolios", type: :request do
  let!(:meta) { create(:stock, symbol: "META", price: 500) }
  let!(:aapl) { create(:stock, symbol: "AAPL", price: 200) }

  let(:valid_params) do
    {
      portfolio: {
        name: "Tech",
        holdings: [ { symbol: "META", shares: "6" }, { symbol: "aapl", shares: "5" } ],
        allocations: [ { symbol: "META", weight: "0.4" }, { symbol: "AAPL", weight: "0.6" } ]
      }
    }
  end

  def create_portfolio(params = valid_params)
    post "/portfolios", params: params, as: :json
  end

  describe "POST /portfolios" do
    it "creates the portfolio with holdings and allocations referenced by symbol" do
      expect { create_portfolio }.to change(Portfolio, :count).by(1)

      expect(response).to have_http_status(:created)
      expect(json).to include("name" => "Tech", "total_value" => "4000.0")
      expect(json["holdings"]).to contain_exactly(
        { "symbol" => "AAPL", "shares" => "5.0", "current_price" => "200.0", "market_value" => "1000.0" },
        { "symbol" => "META", "shares" => "6.0", "current_price" => "500.0", "market_value" => "3000.0" }
      )
      expect(json["allocations"]).to contain_exactly(
        { "symbol" => "AAPL", "weight" => "0.6" },
        { "symbol" => "META", "weight" => "0.4" }
      )
    end

    it "returns 422 when the allocation weights do not sum to 1" do
      valid_params[:portfolio][:allocations][1][:weight] = "0.5"

      expect { create_portfolio }.not_to change(Portfolio, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["errors"]).to include("Allocations weights must sum to 1 (got 0.9)")
    end

    it "returns 422 listing unknown symbols" do
      valid_params[:portfolio][:holdings] << { symbol: "NOPE", shares: 1 }

      expect { create_portfolio }.not_to change(Portfolio, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["errors"]).to eq([ "Unknown stock symbols: NOPE" ])
    end

    it "returns 400 when the portfolio key is missing" do
      create_portfolio({ name: "Tech" })

      expect(response).to have_http_status(:bad_request)
    end
  end

  describe "GET /portfolios" do
    it "lists portfolios" do
      create(:portfolio, name: "A")
      create(:portfolio, name: "B")

      get "/portfolios"

      expect(json.map { |p| p["name"] }).to eq(%w[A B])
    end
  end

  describe "GET /portfolios/:id" do
    it "returns the portfolio detail" do
      create_portfolio
      id = json["id"]

      get "/portfolios/#{id}"

      expect(response).to have_http_status(:ok)
      expect(json).to include("id" => id, "total_value" => "4000.0")
    end

    it "returns null total_value when a held stock has no price" do
      portfolio = create(:portfolio)
      create(:holding, portfolio: portfolio, stock: create(:stock, symbol: "NOPE"))

      get "/portfolios/#{portfolio.id}"

      expect(response).to have_http_status(:ok)
      expect(json["total_value"]).to be_nil
    end

    it "returns 404 for an unknown portfolio" do
      get "/portfolios/0"

      expect(response).to have_http_status(:not_found)
      expect(json["errors"]).to eq([ "Portfolio not found" ])
    end
  end

  describe "GET /portfolios/:id/rebalance" do
    it "returns the orders needed to reach the target allocation" do
      create_portfolio

      get "/portfolios/#{json['id']}/rebalance"

      expect(response).to have_http_status(:ok)
      expect(json).to include("total_value" => "4000.0", "balanced" => false)
      expect(json["orders"]).to eq([
        {
          "symbol" => "META", "action" => "sell", "shares" => "2.8", "amount" => "1400.0", "price" => "500.0",
          "current_shares" => "6.0", "target_shares" => "3.2", "current_weight" => "0.75", "target_weight" => "0.4"
        },
        {
          "symbol" => "AAPL", "action" => "buy", "shares" => "7.0", "amount" => "1400.0", "price" => "200.0",
          "current_shares" => "5.0", "target_shares" => "12.0", "current_weight" => "0.25", "target_weight" => "0.6"
        }
      ])
    end

    it "reports a balanced portfolio with no orders" do
      valid_params[:portfolio][:holdings] = [ { symbol: "META", shares: "4" }, { symbol: "AAPL", shares: "15" } ]
      create_portfolio

      get "/portfolios/#{json['id']}/rebalance"

      expect(json).to include("balanced" => true, "orders" => [])
    end

    it "returns 422 when the portfolio has no allocations" do
      portfolio = create(:portfolio)

      get "/portfolios/#{portfolio.id}/rebalance"

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["errors"].first).to match(/no allocations/)
    end

    it "returns 422 when the allocation weights do not sum to 1" do
      portfolio = create(:portfolio)
      create(:allocation, portfolio: portfolio, stock: meta, weight: "0.5")

      get "/portfolios/#{portfolio.id}/rebalance"

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["errors"]).to eq([ "allocation weights must sum to 1 (got 0.5)" ])
    end

    it "returns 422 when a stock has no price" do
      portfolio = create(:portfolio)
      create(:allocation, portfolio: portfolio, stock: create(:stock, symbol: "NOPE"), weight: 1)

      get "/portfolios/#{portfolio.id}/rebalance"

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["errors"]).to eq([ "NOPE has no price available" ])
    end
  end
end
