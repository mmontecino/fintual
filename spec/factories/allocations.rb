FactoryBot.define do
  factory :allocation do
    portfolio
    stock
    weight { 1 }
  end
end
