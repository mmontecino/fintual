class StocksController < ApplicationController
  def index
    stocks = Stock.includes(:latest_price).order(:symbol)
    render json: stocks.map { |stock| StockSerializer.new(stock).as_json }
  end

  def show
    render json: StockSerializer.new(find_stock).as_json
  end

  # Crea la acción y, si viene "price", registra también su primer precio.
  # Ambas cosas ocurren en una transacción: o se crea todo o nada.
  def create
    stock = Stock.new(stock_params.except(:price))

    Stock.transaction do
      stock.save!
      stock.stock_prices.create!(price: stock_params[:price]) if stock_params[:price].present?
    end

    render json: StockSerializer.new(stock.reload).as_json, status: :created
  end

  private

  def stock_params
    params.expect(stock: %i[symbol name price])
  end

  def find_stock
    Stock.includes(:latest_price).find_by!(symbol: params[:symbol].to_s.upcase)
  end
end
