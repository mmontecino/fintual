FactoryBot.define do
  factory :stock do
    sequence(:symbol) { |n| "TCK#{n}" }
    name { "#{symbol} Inc." }

    # Permite crear una acción con su precio en una línea: create(:stock, price: 100)
    transient do
      price { nil }
    end

    after(:create) do |stock, evaluator|
      create(:stock_price, stock: stock, price: evaluator.price) if evaluator.price
    end
  end
end
