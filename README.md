# Fintual · Portfolio Rebalance

Módulo de gestión de portfolios para una app de inversiones: un `Portfolio` tiene una
colección de `Stock`s, una distribución objetivo (*allocation*, ej: 40% META / 60% AAPL)
y un método de **rebalanceo** que indica qué acciones vender y cuáles comprar para
quedar alineado con esa distribución.

Se expone como una API JSON en Rails, con PostgreSQL, y corre completamente en Docker.

## Cómo se responde al enunciado

El núcleo de la solución son **tres modelos y un servicio**; Rails, la base de datos y la
API son una capa alrededor para poder usarlo y probarlo de punta a punta.

| Lo que pide el enunciado | Dónde está |
|---|---|
| Una clase `Portfolio` con una colección de Stocks | [`Portfolio`](app/models/portfolio.rb) `has_many :holdings` ([`Holding`](app/models/holding.rb): acción + cantidad) |
| Cada `Stock` tiene un método "Current Price" con el último precio disponible | [`Stock#current_price`](app/models/stock.rb) |
| Una colección de Stocks "asignados" con la distribución objetivo (40% META / 60% AAPL) | [`Portfolio`](app/models/portfolio.rb) `has_many :allocations` ([`Allocation`](app/models/allocation.rb): acción + peso) |
| Un método de rebalanceo que diga qué vender y qué comprar | [`Portfolio#rebalance`](app/models/portfolio.rb) → [`Portfolios::RebalanceService`](app/services/portfolios/rebalance_service.rb) |
| Documentación y comentarios del razonamiento | Este README y los comentarios en cada archivo de arriba |

Para revisar la solución basta con leer, en este orden:

1. [`app/services/portfolios/rebalance_service.rb`](app/services/portfolios/rebalance_service.rb): el algoritmo, documentado paso a paso.
2. [`app/models/portfolio.rb`](app/models/portfolio.rb), [`stock.rb`](app/models/stock.rb), [`holding.rb`](app/models/holding.rb) y [`allocation.rb`](app/models/allocation.rb): el modelo de datos y sus validaciones.
3. [`spec/services/portfolios/rebalance_service_spec.rb`](spec/services/portfolios/rebalance_service_spec.rb): el ejemplo del enunciado y los casos borde, como especificación ejecutable.

**¿Por qué Rails y una base de datos para algo "simple"?** En una app real de inversiones
los precios, posiciones y objetivos se guardan y cambian en el tiempo, así que modelarlos
con ActiveRecord refleja cómo viviría este módulo en producción. Aun así, el cálculo está
aislado en un servicio sin efectos secundarios: recibe un portfolio y devuelve una
propuesta de órdenes, sin depender de HTTP ni modificar datos.

## Interpretación del enunciado

El enunciado deja algunos puntos abiertos. Estas son las lecturas que se tomaron y por qué:

| Punto ambiguo | Interpretación | Por qué |
|---|---|---|
| *"Current Price method that receives the last available price"* | `current_price` **devuelve** el último precio registrado; no recibe argumentos. | "Receives" se lee como "obtiene". Para que exista un "último" precio se guarda el historial (`StockPrice`) y se toma el más reciente. Si se necesitara el precio a una fecha, sería un método aparte (ej: `price_at(time)`). |
| *"A collection of Stocks"* | El portfolio tiene **posiciones** (`Holding`): una acción y **cuántas** se tienen. | Una lista de acciones sin cantidades no permite valorizar el portfolio ni calcular cuánto vender o comprar. |
| *"40% META, 60% APPL"* | Cada peso es una **fracción** entre 0 y 1 (`0.4`), y la suma debe ser 1. | Opera directo en las fórmulas (`total × peso`) y evita ambigüedad entre `40` y `0.40`. Se admite una tolerancia de `0.0001` por redondeo. |
| Acción que se tiene pero **no está** en la distribución | Su peso objetivo es 0%, así que se **vende completa**. | Si no forma parte del objetivo, no debería quedar en el portfolio balanceado. |
| Portfolio **sin** distribución objetivo | Se responde con error, no con "vender todo". | Lo más probable es que falte configurar el objetivo, no que se quiera liquidar el portfolio. |
| Qué debe entregar el rebalanceo | Una **propuesta** de órdenes (acción, cantidad de acciones y monto), sin ejecutarlas. | "Know which Stocks should be sold and which ones should be bought": se pide saber qué hacer, no hacerlo. |
| ¿Entra o sale dinero? | No. El rebalanceo es **autofinanciado**: las ventas pagan las compras. | Es el caso base de un rebalanceo; aportes y retiros quedan como mejora. |
| ¿Acciones enteras o fraccionarias? | **Fraccionarias** (6 decimales). | Permiten llegar exacto al objetivo, como en las apps de inversión modernas. Con acciones enteras habría que redondear y quedaría caja sin invertir. |

## Stack

| Pieza | Versión |
|---|---|
| Ruby | 3.3 |
| Rails (modo API) | 8.1 |
| PostgreSQL | 16 |
| Tests | RSpec 8, FactoryBot, shoulda-matchers |
| Estilo | RuboCop (rubocop-rails-omakase) |

## Cómo correrlo

Requisito: Docker con `docker compose`.

```bash
# Levanta PostgreSQL y la API en http://localhost:3000 (crea y migra la base)
docker compose up api

# Carga datos de ejemplo (el escenario del enunciado), en otra terminal
docker compose run --rm api bin/rails db:seed

# Corre la suite de tests
docker compose run --rm test

# Linter
docker compose run --rm --no-deps test bin/rubocop
```

Con los seeds cargados, el rebalanceo del portfolio de ejemplo ("Tech 40/60") se obtiene con:

```bash
curl -s localhost:3000/portfolios              # para ver el id (1 en una base recién creada)
curl -s localhost:3000/portfolios/1/rebalance
```

### Uso desde la consola

El rebalanceo es un método del propio `Portfolio`, así que se puede usar sin pasar por HTTP:

```bash
docker compose run --rm api bin/rails console
```

```ruby
portfolio = Portfolio.find_by!(name: "Tech 40/60")   # creado por los seeds

portfolio.total_value.to_s("F")   # => "4500.0"

result = portfolio.rebalance      # => Portfolios::RebalanceService::Result
result.balanced?                  # => false

result.orders.each do |order|
  puts "#{order.action} #{order.symbol} #{order.shares.to_s('F')} acciones ($#{order.amount.to_s('F')})"
end
# sell META 2.4 acciones ($1200.0)
# sell TSLA 2.0 acciones ($500.0)
# buy AAPL 8.5 acciones ($1700.0)

result.orders.first
# => #<data Portfolios::RebalanceService::Order symbol="META", action=:sell, shares=0.24e1,
#    amount=0.12e4, price=0.5e3, current_shares=0.6e1, target_shares=0.36e1,
#    current_weight=0.666667e0, target_weight=0.4e0>
```

Los valores numéricos son `BigDecimal`; `to_s("F")` los muestra en notación decimal.

#### Cambiar la distribución objetivo

`Portfolio#update_allocations!` reemplaza la distribución **completa** a partir de un hash
símbolo → peso. Se reemplaza entera (en vez de agregar acciones de a una) porque los pesos
solo tienen sentido en conjunto: siempre deben sumar 1.

Ejemplo: pasar de 40% META / 60% AAPL a 30% META / 50% AAPL / 20% GOOGL.

```ruby
# 1. La acción nueva tiene que existir y tener precio
googl = Stock.create!(symbol: "GOOGL", name: "Alphabet")
googl.stock_prices.create!(price: 150)

# 2. Se define la nueva distribución en una sola operación
portfolio.update_allocations!("META" => "0.3", "AAPL" => "0.5", "GOOGL" => "0.2")

# 3. El rebalanceo usa el nuevo objetivo
portfolio.rebalance.orders.each do |order|
  puts "#{order.action} #{order.symbol} #{order.shares.to_s('F')} acciones ($#{order.amount.to_s('F')})"
end
# sell META 3.3 acciones ($1650.0)
# sell TSLA 2.0 acciones ($500.0)
# buy AAPL 6.25 acciones ($1250.0)
# buy GOOGL 6.0 acciones ($900.0)
```

Comportamiento:

- Las acciones que ya estaban en el objetivo **actualizan** su peso; las nuevas se **agregan**.
- Las que no vienen en el hash **salen** del objetivo (si se tienen, el rebalanceo propone venderlas).
- Los símbolos no distinguen mayúsculas: `meta:` o `"meta"` equivalen a `"META"`.
- Es **todo o nada**: si algo es inválido se lanza una excepción y no se modifica ningún peso.

```ruby
portfolio.update_allocations!("META" => "0.5", "AAPL" => "0.4")
# => ActiveRecord::RecordInvalid: Validation failed: Allocations weights must sum to 1 (got 0.9)

portfolio.update_allocations!("META" => "0.5", "AMZN" => "0.5")
# => Portfolio::UnknownStockError: Unknown stock symbols: AMZN
```

> **Ojo:** crear una `Allocation` directamente (`Allocation.create!(portfolio:, stock:, weight:)`)
> no pasa por la validación de `Portfolio`, así que puede dejar pesos que no suman 1. Por eso
> el rebalanceo vuelve a verificarlo antes de calcular y, si no cuadran, falla en vez de
> proponer órdenes incorrectas:
>
> ```ruby
> portfolio.rebalance
> # => Portfolios::RebalanceService::InvalidAllocationError: allocation weights must sum to 1 (got 1.1)
> ```
>
> Para modificar el objetivo, usar siempre `update_allocations!`.

## Modelo de dominio

```
Stock ──< StockPrice            historial de precios; el último es el "current price"
  │
  ├──< Holding >── Portfolio    lo que el portfolio TIENE (cantidad de acciones)
  └──< Allocation >─┘           lo que el portfolio QUIERE tener (peso objetivo)
```

- **`Stock`**: acción identificada por su ticker (`symbol`, único, normalizado a mayúsculas).
  `Stock#current_price` devuelve el **último precio disponible** (o `nil` si no tiene).
- **`StockPrice`**: cada observación de precio con su `recorded_at`. Se guarda el historial
  en vez de un único campo `price` para no perder trazabilidad; el precio actual es
  simplemente el más reciente.
- **`Holding`**: posición actual, `shares` acciones de un `Stock` (se permiten fracciones).
- **`Allocation`**: peso objetivo de un `Stock` como fracción del valor total (`0.4` = 40%).
- **`Portfolio`**: agrupa holdings y allocations. Valida que los pesos sumen 100% y que no
  haya acciones repetidas. `total_value` valoriza la posición actual.

La distinción entre *holdings* y *allocations* es la clave del ejercicio: el enunciado
habla de "una colección de Stocks" (lo que se tiene) y de "una colección de Stocks
asignados" (lo que se busca). Rebalancear es llevar la primera hacia la segunda.

## Rebalanceo

La lógica vive en un service object, `Portfolios::RebalanceService`
([app/services/portfolios/rebalance_service.rb](app/services/portfolios/rebalance_service.rb)),
para mantener los modelos livianos y el cálculo aislado y fácil de testear.
`Portfolio#rebalance` es un atajo que delega en él.

### Algoritmo

1. **Valorizar** la posición actual: `total = Σ (acciones × precio actual)`.
2. Tomar la **unión** de las acciones que se tienen y las que se quieren tener.
3. Para cada acción:
   - `valor objetivo = total × peso` (peso 0 si no está en la allocation)
   - `acciones objetivo = valor objetivo / precio`, **truncado** a 6 decimales
   - `diferencia = acciones objetivo − acciones actuales`
   - diferencia > 0 ⇒ **comprar**; < 0 ⇒ **vender**; 0 ⇒ nada que hacer
4. Ordenar: **ventas primero** (liberan el dinero), luego compras.

### Ejemplo (los seeds)

Precios: META 500, AAPL 200, TSLA 250. Objetivo: 40% META / 60% AAPL.

| Acción | Tiene | Valor | Peso actual | Peso objetivo | Valor objetivo | Acciones objetivo | Orden |
|---|---|---|---|---|---|---|---|
| META | 6 | 3000 | 66.7% | 40% | 1800 | 3.6 | **vender 2.4** (1200) |
| AAPL | 5 | 1000 | 22.2% | 60% | 2700 | 13.5 | **comprar 8.5** (1700) |
| TSLA | 2 | 500 | 11.1% | 0% | 0 | 0 | **vender 2** (500) |
| **Total** | | **4500** | | | | | vende 1700, compra 1700 |

TSLA no está en la distribución objetivo, así que se vende completa.

### Supuestos y decisiones

- **Rebalanceo autofinanciado**: no entra ni sale dinero, solo se redistribuye el valor
  actual. Lo que se compra se paga con lo que se vende.
- **Acciones fraccionarias** (6 decimales), como en las apps de inversión modernas.
  Permite llegar exacto a la distribución objetivo.
- **Truncar, no redondear**: al truncar las acciones objetivo, el total comprado nunca
  supera al total vendido. El remanente (fracciones de centavo) queda como caja.
- **`BigDecimal` en todo**: precios, acciones y pesos se guardan como `decimal` en la base
  y se operan como `BigDecimal`. `Float` introduciría errores de redondeo con dinero.
- **Tolerancia en los pesos** (`0.0001`): hay distribuciones que no se pueden escribir
  exactas con 6 decimales (tres tercios = `0.333333 × 3 = 0.999999`).
- **Solo lectura**: el servicio *propone* órdenes, no modifica los holdings ni las ejecuta.
  Ejecutarlas (contra un broker, registrando transacciones) es otra responsabilidad.
- **Errores explícitos**: si el portfolio no tiene allocations (`MissingAllocationError`),
  sus pesos no suman 1 (`InvalidAllocationError`) o una acción involucrada no tiene precio
  (`Portfolio::MissingPriceError`), no se adivina: se informa el error (HTTP 422).
- **Sin N+1**: holdings y allocations se cargan precargando el último precio de cada
  acción (`has_one :latest_price`), con una cantidad de consultas constante.

## API

Todas las respuestas son JSON. Los decimales se devuelven como **string** para no perder
precisión al parsear. Los errores siempre tienen la forma `{ "errors": ["..."] }`
(400 parámetros faltantes, 404 no encontrado, 422 datos inválidos o no rebalanceable).

| Método | Ruta | Descripción |
|---|---|---|
| `GET` | `/stocks` | Lista acciones con su precio actual |
| `POST` | `/stocks` | Crea una acción, con precio inicial opcional |
| `GET` | `/stocks/:symbol` | Detalle de una acción (ej: `/stocks/AAPL`) |
| `GET` | `/stocks/:symbol/prices` | Historial de precios, más reciente primero |
| `POST` | `/stocks/:symbol/prices` | Registra un precio (pasa a ser el actual) |
| `GET` | `/portfolios` | Lista portfolios |
| `POST` | `/portfolios` | Crea un portfolio con holdings y allocations por símbolo |
| `GET` | `/portfolios/:id` | Detalle valorizado |
| `GET` | `/portfolios/:id/rebalance` | Órdenes para llegar a la distribución objetivo |

### Ejemplos

```bash
# Crear acciones con su precio
curl -s -X POST localhost:3000/stocks -H 'Content-Type: application/json' \
  -d '{"stock": {"symbol": "META", "name": "Meta Platforms", "price": "500"}}'
curl -s -X POST localhost:3000/stocks -H 'Content-Type: application/json' \
  -d '{"stock": {"symbol": "AAPL", "name": "Apple", "price": "200"}}'

# Registrar un nuevo precio
curl -s -X POST localhost:3000/stocks/AAPL/prices -H 'Content-Type: application/json' \
  -d '{"price": {"price": "205.5"}}'

# Crear un portfolio (las acciones se referencian por símbolo)
curl -s -X POST localhost:3000/portfolios -H 'Content-Type: application/json' -d '{
  "portfolio": {
    "name": "Tech",
    "holdings":    [{"symbol": "META", "shares": "6"},   {"symbol": "AAPL", "shares": "5"}],
    "allocations": [{"symbol": "META", "weight": "0.4"}, {"symbol": "AAPL", "weight": "0.6"}]
  }
}'

# Rebalanceo
curl -s localhost:3000/portfolios/1/rebalance
```

Respuesta del rebalanceo (META 6 × 500, AAPL 5 × 200, objetivo 40/60):

```json
{
  "portfolio_id": 1,
  "total_value": "4000.0",
  "balanced": false,
  "orders": [
    {
      "symbol": "META", "action": "sell", "shares": "2.8", "amount": "1400.0", "price": "500.0",
      "current_shares": "6.0", "target_shares": "3.2", "current_weight": "0.75", "target_weight": "0.4"
    },
    {
      "symbol": "AAPL", "action": "buy", "shares": "7.0", "amount": "1400.0", "price": "200.0",
      "current_shares": "5.0", "target_shares": "12.0", "current_weight": "0.25", "target_weight": "0.6"
    }
  ]
}
```

## Estructura

```
app/
  models/            Stock, StockPrice, Portfolio, Holding, Allocation
  services/portfolios/rebalance_service.rb   lógica de rebalanceo
  controllers/       stocks, stock_prices, portfolios (+ manejo de errores en ApplicationController)
  serializers/       representación JSON de cada recurso
spec/
  models/            validaciones, current_price, total_value
  services/          casos del rebalanceo (incluye el ejemplo del enunciado y casos borde)
  requests/          endpoints de la API
db/seeds.rb          escenario de ejemplo
```

## Posibles mejoras

- **Umbral de rebalanceo**: no generar órdenes por desviaciones mínimas (ej: < 1%), para
  evitar operaciones de montos irrisorios.
- **Costos de transacción** y montos mínimos por orden.
- **Acciones enteras** para mercados sin fracciones: requiere un algoritmo de asignación
  (ej: greedy por mayor desviación) y deja más caja remanente.
- **Aporte o retiro de dinero** junto con el rebalanceo (rebalancear usando caja nueva en
  vez de vender).
- Ejecución de órdenes, autenticación y paginación de listados.
