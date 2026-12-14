class PortfoliosController < ApplicationController
  # Se lanza cuando el cliente referencia un símbolo que no existe
  class UnknownSymbolError < StandardError; end

  rescue_from UnknownSymbolError do |error|
    render_errors [ error.message ], status: :unprocessable_content
  end

  def index
    portfolios = Portfolio.order(:id)
    render json: portfolios.map { |portfolio| { id: portfolio.id, name: portfolio.name } }
  end

  def show
    render json: PortfolioSerializer.new(find_portfolio).as_json
  end

  # Recibe holdings y allocations identificando las acciones por símbolo
  # (más natural para quien consume la API que usar ids internos):
  #
  #   {
  #     "portfolio": {
  #       "name": "Tech",
  #       "holdings":    [{ "symbol": "META", "shares": "6" }],
  #       "allocations": [{ "symbol": "META", "weight": "0.4" }, ...]
  #     }
  #   }
  def create
    portfolio = Portfolio.create!(
      name: portfolio_params[:name],
      holdings_attributes: with_stock_ids(portfolio_params[:holdings]),
      allocations_attributes: with_stock_ids(portfolio_params[:allocations])
    )

    render json: PortfolioSerializer.new(portfolio).as_json, status: :created
  end

  # El cálculo lo hace el servicio; el controller solo traduce el resultado a JSON
  def rebalance
    result = Portfolios::RebalanceService.call(find_portfolio)
    render json: RebalanceSerializer.new(result).as_json
  end

  private

  def find_portfolio
    Portfolio.find(params[:id])
  end

  def portfolio_params
    params.expect(portfolio: [ :name, holdings: [ %i[symbol shares] ], allocations: [ %i[symbol weight] ] ])
  end

  # Traduce [{ symbol: "META", ... }] a [{ stock_id: 1, ... }] con una sola consulta.
  # Si algún símbolo no existe se rechaza la petición indicando cuáles faltan.
  def with_stock_ids(items)
    items = Array(items).map(&:to_h)
    symbols = items.map { |item| item["symbol"].to_s.strip.upcase }
    stock_ids = Stock.where(symbol: symbols).pluck(:symbol, :id).to_h

    unknown = symbols.uniq - stock_ids.keys
    raise UnknownSymbolError, "Unknown stock symbols: #{unknown.join(', ')}" if unknown.any?

    items.zip(symbols).map { |item, symbol| item.except("symbol").merge("stock_id" => stock_ids[symbol]) }
  end
end
