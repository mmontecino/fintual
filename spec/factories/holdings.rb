FactoryBot.define do
  factory :holding do
    portfolio
    stock
    shares { 10 }
  end
end
