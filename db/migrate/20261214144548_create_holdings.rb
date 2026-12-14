class CreateHoldings < ActiveRecord::Migration[8.1]
  def change
    # Posición actual del portfolio: cuántas acciones de cada Stock se tienen.
    create_table :holdings do |t|
      t.references :portfolio, null: false, foreign_key: true
      t.references :stock, null: false, foreign_key: true
      # Se permiten acciones fraccionarias (6 decimales)
      t.decimal :shares, precision: 18, scale: 6, null: false

      t.timestamps
    end
    # Una sola posición por acción dentro de un portfolio
    add_index :holdings, [ :portfolio_id, :stock_id ], unique: true
  end
end
