class CreateAllocations < ActiveRecord::Migration[8.1]
  def change
    # Distribución objetivo del portfolio: qué fracción del valor total debería
    # estar en cada Stock (ej: META 0.4, AAPL 0.6).
    create_table :allocations do |t|
      t.references :portfolio, null: false, foreign_key: true
      t.references :stock, null: false, foreign_key: true
      # Peso como fracción entre 0 y 1 (0.4 = 40%)
      t.decimal :weight, precision: 7, scale: 6, null: false

      t.timestamps
    end
    # Un solo peso objetivo por acción dentro de un portfolio
    add_index :allocations, [ :portfolio_id, :stock_id ], unique: true
  end
end
