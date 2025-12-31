# =============================================================================
# Makefile - Comandos para gestionar el proyecto Flash Sales (Elixir)
# =============================================================================
# Este archivo proporciona comandos convenientes para desarrollo, testing
# y despliegue de la aplicación.
#
# Uso: make <comando>
# =============================================================================

.PHONY: help setup deps compile run server test clean db.create db.migrate db.reset db.seed format lint

# Variables de entorno por defecto
MIX_ENV ?= dev
PORT ?= 4000

# =============================================================================
# Ayuda
# =============================================================================

help: ## Muestra esta ayuda
	@echo "Flash Sales - Sistema de Ventas Flash (Elixir)"
	@echo ""
	@echo "Comandos disponibles:"
	@echo ""
	@grep -E '^[a-zA-Z_.-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'
	@echo ""

# =============================================================================
# Setup y dependencias
# =============================================================================

setup: deps db.setup ## Configura el proyecto completo (deps + db)
	@echo "✅ Proyecto configurado correctamente"

deps: ## Descarga las dependencias
	@echo "📦 Descargando dependencias..."
	mix deps.get

compile: ## Compila el proyecto
	@echo "🔨 Compilando..."
	mix compile

# =============================================================================
# Servidor y ejecución
# =============================================================================

run: ## Inicia el servidor en modo interactivo (iex)
	@echo "🚀 Iniciando servidor en http://localhost:$(PORT)..."
	iex -S mix phx.server

server: ## Inicia el servidor sin consola interactiva
	@echo "🚀 Iniciando servidor en http://localhost:$(PORT)..."
	mix phx.server

start: server ## Alias para server

# =============================================================================
# Base de datos
# =============================================================================

db.create: ## Crea la base de datos
	@echo "🗄️  Creando base de datos..."
	mix ecto.create

db.migrate: ## Ejecuta las migraciones
	@echo "🔄 Ejecutando migraciones..."
	mix ecto.migrate

db.rollback: ## Revierte la última migración
	@echo "⏪ Revirtiendo última migración..."
	mix ecto.rollback

db.reset: ## Elimina y recrea la base de datos
	@echo "🔄 Reseteando base de datos..."
	mix ecto.drop
	mix ecto.create
	mix ecto.migrate

db.setup: db.create db.migrate ## Crea y migra la base de datos
	@echo "✅ Base de datos configurada"

db.seed: ## Ejecuta los seeds
	@echo "🌱 Ejecutando seeds..."
	mix run priv/repo/seeds.exs

# =============================================================================
# Testing
# =============================================================================

test: ## Ejecuta todos los tests
	@echo "🧪 Ejecutando tests..."
	mix test

test.watch: ## Ejecuta tests en modo watch
	@echo "🧪 Ejecutando tests en modo watch..."
	mix test.watch

# =============================================================================
# Calidad de código
# =============================================================================

format: ## Formatea el código
	@echo "✨ Formateando código..."
	mix format

format.check: ## Verifica el formato del código
	@echo "🔍 Verificando formato..."
	mix format --check-formatted

lint: ## Ejecuta el linter (Credo)
	@echo "🔍 Ejecutando linter..."
	mix credo

dialyzer: ## Ejecuta análisis de tipos (Dialyzer)
	@echo "🔍 Ejecutando Dialyzer..."
	mix dialyzer

# =============================================================================
# Limpieza
# =============================================================================

clean: ## Limpia archivos compilados
	@echo "🧹 Limpiando..."
	mix clean
	rm -rf _build deps

clean.deps: ## Limpia dependencias
	@echo "🧹 Limpiando dependencias..."
	rm -rf deps

# =============================================================================
# Producción
# =============================================================================

release: ## Genera un release de producción
	@echo "📦 Generando release..."
	MIX_ENV=prod mix release

# =============================================================================
# Docker (opcional)
# =============================================================================

docker.build: ## Construye la imagen Docker
	@echo "🐳 Construyendo imagen Docker..."
	docker build -t flash_sales:latest .

docker.run: ## Ejecuta el contenedor Docker
	@echo "🐳 Ejecutando contenedor..."
	docker run -p $(PORT):$(PORT) --env-file .env flash_sales:latest

# =============================================================================
# Utilidades de desarrollo
# =============================================================================

routes: ## Muestra todas las rutas
	@echo "🛣️  Rutas disponibles:"
	mix phx.routes

console: ## Abre la consola interactiva
	@echo "💻 Abriendo consola..."
	iex -S mix

# =============================================================================
# Ejemplos de peticiones HTTP (para testing manual)
# =============================================================================

example.create-product: ## Ejemplo: crear un producto
	@echo "📝 Creando producto de ejemplo..."
	curl -X POST http://localhost:$(PORT)/api/products \
		-H "Content-Type: application/json" \
		-d '{"name": "iPhone 15", "stock": 100, "price": 999.99}'

example.get-product: ## Ejemplo: obtener un producto (requiere ID)
	@echo "📝 Obteniendo producto..."
	@echo "Uso: curl http://localhost:$(PORT)/api/products/<product_id>"

example.create-order: ## Ejemplo: crear una orden (requiere IDs)
	@echo "📝 Creando orden de ejemplo..."
	@echo 'Uso: curl -X POST http://localhost:$(PORT)/api/orders \'
	@echo '  -H "Content-Type: application/json" \'
	@echo '  -d '\''{"product_id": "<uuid>", "user_id": "<uuid>", "quantity": 2}'\'''

example.health: ## Ejemplo: health check
	@echo "📝 Health check..."
	curl http://localhost:$(PORT)/health
