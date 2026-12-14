# Datos de ejemplo para probar la API. Son idempotentes: se pueden correr varias
# veces sin duplicar registros (bin/rails db:seed).
#
# Escenario: el ejemplo del enunciado, un portfolio que apunta a 40% META / 60% AAPL,
# pero que hoy está cargado hacia META (75% / 25%). Incluye además una acción en
# cartera que no forma parte del objetivo (TSLA) para mostrar que se vende completa.

stocks = {
  "META" => { name: "Meta Platforms", prices: [ 480, 495, 500 ] },
  "AAPL" => { name: "Apple", prices: [ 190, 198, 200 ] },
  "TSLA" => { name: "Tesla", prices: [ 260, 250 ] }
}

stocks.each do |symbol, data|
  stock = Stock.find_or_create_by!(symbol: symbol) { |s| s.name = data[:name] }

  # Historial de precios diario; el último es el "current price"
  data[:prices].reverse.each_with_index do |price, days_ago|
    recorded_at = days_ago.days.ago.beginning_of_day
    stock.stock_prices.find_or_create_by!(recorded_at: recorded_at) { |p| p.price = price }
  end
end

meta, aapl, tsla = Stock.where(symbol: %w[META AAPL TSLA]).index_by(&:symbol).values_at("META", "AAPL", "TSLA")

Portfolio.find_or_create_by!(name: "Tech 40/60") do |portfolio|
  # Posición actual: META 6 × 500 = 3000, AAPL 5 × 200 = 1000, TSLA 2 × 250 = 500
  portfolio.holdings.build(stock: meta, shares: 6)
  portfolio.holdings.build(stock: aapl, shares: 5)
  portfolio.holdings.build(stock: tsla, shares: 2)

  # Objetivo: 40% META, 60% AAPL (TSLA no está en el objetivo)
  portfolio.allocations.build(stock: meta, weight: "0.4")
  portfolio.allocations.build(stock: aapl, weight: "0.6")
end

puts "Seeds cargados: #{Stock.count} acciones, #{Portfolio.count} portfolio(s)"
