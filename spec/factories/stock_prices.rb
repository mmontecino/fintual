FactoryBot.define do
  factory :stock_price do
    stock
    price { 100 }
    recorded_at { Time.current }
  end
end
