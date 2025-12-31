# =============================================================================
# Migración: Crear tabla de órdenes
# =============================================================================

defmodule FlashSales.Repo.Migrations.CreateOrders do
  use Ecto.Migration

  def change do
    create table(:orders, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :product_id, references(:products, type: :binary_id, on_delete: :nothing), null: false
      add :user_id, references(:users, type: :binary_id, on_delete: :nothing), null: false
      add :quantity, :integer, null: false
      add :status, :string, null: false, default: "PENDING"
      add :created_at, :utc_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :utc_datetime, null: false, default: fragment("NOW()")
    end

    # Índices para búsquedas frecuentes
    create index(:orders, [:product_id])
    create index(:orders, [:user_id])
    create index(:orders, [:status])

    # Constraint para validar estados válidos
    create constraint(:orders, :valid_status,
      check: "status IN ('PENDING', 'CONFIRMED', 'FAILED')"
    )

    # Constraint para validar cantidad positiva
    create constraint(:orders, :positive_quantity,
      check: "quantity > 0"
    )
  end
end
