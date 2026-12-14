# Historial de precios de una acción. Registrar un precio nuevo actualiza
# automáticamente el current_price de la acción (es el más reciente).
class StockPricesController < ApplicationController
  before_action :set_stock

  def index
    prices = @stock.stock_prices.order(recorded_at: :desc, id: :desc)
    render json: prices.map { |price| serialize(price) }
  end

  def create
    price = @stock.stock_prices.create!(price_params)
    render json: serialize(price), status: :created
  end

  private

  def set_stock
    @stock = Stock.find_by!(symbol: params[:stock_symbol].to_s.upcase)
  end

  # recorded_at es opcional: si no viene se asume "ahora"
  def price_params
    params.expect(price: %i[price recorded_at])
  end

  def serialize(price)
    { symbol: @stock.symbol, price: price.price, recorded_at: price.recorded_at }
  end
end
