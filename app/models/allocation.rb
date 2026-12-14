# Peso objetivo de una acción dentro del portfolio, como fracción del valor total.
# Ej: weight 0.4 => el 40% del valor del portfolio debería estar en esta acción.
class Allocation < ApplicationRecord
  belongs_to :portfolio
  belongs_to :stock

  # 0 se excluye: una acción que no se quiere tener simplemente no se asigna
  validates :weight, presence: true, numericality: { greater_than: 0, less_than_or_equal_to: 1 }
  validates :stock_id, uniqueness: { scope: :portfolio_id }
end
