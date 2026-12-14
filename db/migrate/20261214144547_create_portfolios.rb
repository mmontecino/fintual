class CreatePortfolios < ActiveRecord::Migration[8.1]
  def change
    create_table :portfolios do |t|
      t.string :name, null: false

      t.timestamps
    end
  end
end
