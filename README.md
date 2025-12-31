# Flash Sales - High Concurrency Flash Sales System (Elixir/Phoenix)

> **Note:** This is an Elixir/Phoenix version of the original Go implementation. This project was built with AI assistance using Claude Opus 4.5.

High-concurrency backend system for flash sales with limited stock, designed to handle thousands of simultaneous purchase requests without overselling.

## Features

- ✅ Atomic stock decrement using Lua scripts in Redis
- ✅ Asynchronous order processing with worker pool
- ✅ Cache-first architecture with PostgreSQL as source of truth
- ✅ Retry mechanisms with exponential backoff
- ✅ Automatic rollback on failures

## Requirements

- Elixir 1.14+
- PostgreSQL 14+
- Redis 7+

## Installation

```bash
# Clone and navigate to directory
cd elixir_version

# Install dependencies
make deps

# Setup database
make db.setup

# (Optional) Load test data
make db.seed
```

## Running

```bash
# Start server
make server

# Or with interactive console
make run
```

The server will be available at http://localhost:4000

## API Endpoints

### Products

```bash
# Create product
curl -X POST http://localhost:4000/api/products \
  -H "Content-Type: application/json" \
  -d '{"name": "iPhone 15", "stock": 100, "price": 999.99}'

# Get product
curl http://localhost:4000/api/products/{product_id}

# Check stock
curl http://localhost:4000/api/products/{product_id}/stock
```

### Orders

```bash
# Create order
curl -X POST http://localhost:4000/api/orders \
  -H "Content-Type: application/json" \
  -d '{
    "product_id": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
    "user_id": "11111111-1111-1111-1111-111111111111",
    "quantity": 2
  }'
```

### Health Check

```bash
curl http://localhost:4000/health
```

## Architecture

```
lib/
├── flash_sales/
│   ├── application.ex          # Main supervisor
│   ├── repo.ex                 # Ecto repository
│   ├── domain/                 # Domain entities
│   │   ├── product.ex
│   │   ├── order.ex
│   │   ├── user.ex
│   │   ├── queue_order.ex
│   │   └── errors.ex
│   ├── ports/                  # Behaviours (interfaces)
│   │   ├── product_repository.ex
│   │   ├── order_repository.ex
│   │   ├── cache_repository.ex
│   │   └── queue_repository.ex
│   ├── adapters/               # Implementations
│   │   ├── postgres/
│   │   │   ├── product_repository.ex
│   │   │   └── order_repository.ex
│   │   └── redis/
│   │       ├── cache_repository.ex
│   │       └── queue_repository.ex
│   └── services/               # Business logic
│       ├── product_service.ex
│       ├── order_service.ex
│       └── order_worker.ex
└── flash_sales_web/
    ├── endpoint.ex
    ├── router.ex
    └── controllers/
        ├── product_controller.ex
        ├── order_controller.ex
        └── health_controller.ex
```

## Order Flow

1. HTTP request validates and atomically decrements stock in Redis
2. Order created in PostgreSQL with PENDING status
3. Job enqueued in Redis
4. Worker processes: validates stock in DB, confirms order, decrements stock in DB
5. On failure: rollback stock in Redis, order marked as FAILED

## Useful Commands

```bash
make help          # Show all available commands
make server        # Start server
make test          # Run tests
make format        # Format code
make lint          # Run linter
make db.reset      # Reset database
```

## License

MIT
