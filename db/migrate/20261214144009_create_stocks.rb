class CreateStocks < ActiveRecord::Migration[8.1]
  def change
    create_table :stocks do |t|
      # Ticker de la acción (ej: "AAPL"). Es el identificador de negocio.
      t.string :symbol, null: false
      t.string :name

      t.timestamps
    end
    add_index :stocks, :symbol, unique: true
  end
end
