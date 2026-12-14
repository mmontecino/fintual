# Posición del portfolio en una acción: cuántas acciones se tienen hoy.
class Holding < ApplicationRecord
  belongs_to :portfolio
  belongs_to :stock

  validates :shares, presence: true, numericality: { greater_than: 0 }
  validates :stock_id, uniqueness: { scope: :portfolio_id }

  # Valor de mercado de la posición: acciones × último precio disponible.
  def market_value
    price = stock.current_price
    raise Portfolio::MissingPriceError, "#{stock.symbol} has no price available" if price.nil?

    shares * price
  end
end
