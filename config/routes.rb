Rails.application.routes.draw do
  # Health check de Rails (útil para Docker / load balancers)
  get "up" => "rails/health#show", as: :rails_health_check

  # Las acciones se identifican por su ticker en la URL: /stocks/AAPL
  resources :stocks, only: %i[index show create], param: :symbol do
    resources :prices, only: %i[index create], controller: "stock_prices"
  end

  resources :portfolios, only: %i[index show create] do
    # Propuesta de rebalanceo (solo lectura, no ejecuta órdenes)
    get :rebalance, on: :member
  end
end
