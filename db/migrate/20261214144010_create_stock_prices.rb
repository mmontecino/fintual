class CreateStockPrices < ActiveRecord::Migration[8.1]
  def change
    # Historial de precios: en vez de guardar un único precio en la tabla stocks,
    # se registra cada observación. El "precio actual" es la observación más reciente.
    create_table :stock_prices do |t|
      t.references :stock, null: false, foreign_key: true
      # decimal (no float) para evitar errores de redondeo al operar con dinero
      t.decimal :price, precision: 18, scale: 6, null: false
      t.datetime :recorded_at, null: false

      t.timestamps
    end
    # Índice compuesto para obtener rápido el último precio de cada acción
    add_index :stock_prices, [ :stock_id, :recorded_at ]
  end
end
