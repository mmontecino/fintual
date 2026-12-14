# Una observación del precio de una acción en un momento dado.
class StockPrice < ApplicationRecord
  belongs_to :stock, touch: true

  validates :price, presence: true, numericality: { greater_than: 0 }
  validates :recorded_at, presence: true

  # Si no se indica el momento del precio, se asume "ahora"
  before_validation { self.recorded_at ||= Time.current }
end
