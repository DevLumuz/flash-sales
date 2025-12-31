# =============================================================================
# Seeds.exs - Datos iniciales para desarrollo
# =============================================================================
# Este script crea datos de prueba para desarrollo local.
# Ejecutar con: mix run priv/repo/seeds.exs
# =============================================================================

alias FlashSales.Repo

# Crear usuarios de prueba
users = [
  %{
    id: "11111111-1111-1111-1111-111111111111",
    name: "Usuario Test 1",
    status: "ACTIVE",
    created_at: DateTime.utc_now() |> DateTime.truncate(:second),
    updated_at: DateTime.utc_now() |> DateTime.truncate(:second)
  },
  %{
    id: "22222222-2222-2222-2222-222222222222",
    name: "Usuario Test 2",
    status: "ACTIVE",
    created_at: DateTime.utc_now() |> DateTime.truncate(:second),
    updated_at: DateTime.utc_now() |> DateTime.truncate(:second)
  }
]

Repo.insert_all("users", users, on_conflict: :nothing)
IO.puts("✅ Usuarios de prueba creados")

# Crear productos de prueba
products = [
  %{
    id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
    name: "iPhone 15 Pro",
    stock: 100,
    price: Decimal.new("999.99"),
    status: "AVAILABLE",
    created_at: DateTime.utc_now() |> DateTime.truncate(:second),
    updated_at: DateTime.utc_now() |> DateTime.truncate(:second)
  },
  %{
    id: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb",
    name: "MacBook Pro M3",
    stock: 50,
    price: Decimal.new("2499.99"),
    status: "AVAILABLE",
    created_at: DateTime.utc_now() |> DateTime.truncate(:second),
    updated_at: DateTime.utc_now() |> DateTime.truncate(:second)
  },
  %{
    id: "cccccccc-cccc-cccc-cccc-cccccccccccc",
    name: "AirPods Pro",
    stock: 200,
    price: Decimal.new("249.99"),
    status: "AVAILABLE",
    created_at: DateTime.utc_now() |> DateTime.truncate(:second),
    updated_at: DateTime.utc_now() |> DateTime.truncate(:second)
  }
]

Repo.insert_all("products", products, on_conflict: :nothing)
IO.puts("✅ Productos de prueba creados")

IO.puts("")
IO.puts("🎉 Seeds completados!")
IO.puts("")
IO.puts("Usuarios disponibles:")
IO.puts("  - 11111111-1111-1111-1111-111111111111 (Usuario Test 1)")
IO.puts("  - 22222222-2222-2222-2222-222222222222 (Usuario Test 2)")
IO.puts("")
IO.puts("Productos disponibles:")
IO.puts("  - aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa (iPhone 15 Pro - $999.99)")
IO.puts("  - bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb (MacBook Pro M3 - $2499.99)")
IO.puts("  - cccccccc-cccc-cccc-cccc-cccccccccccc (AirPods Pro - $249.99)")
