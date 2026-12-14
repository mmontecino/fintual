# Imagen de desarrollo/test para la API de portfolios.
FROM ruby:3.3-slim

# Dependencias de sistema: compilación de gems nativas y cliente de PostgreSQL (gem pg)
RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends build-essential libpq-dev libyaml-dev git && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Se instalan las gems antes de copiar el código para aprovechar la caché de capas de Docker
COPY Gemfile Gemfile.lock ./
RUN bundle install

COPY . .

EXPOSE 3000

CMD ["bin/rails", "server", "-b", "0.0.0.0", "-p", "3000"]
