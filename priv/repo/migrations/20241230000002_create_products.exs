# =============================================================================
# Migración: Crear tabla de productos
# =============================================================================

defmodule FlashSales.Repo.Migrations.CreateProducts do
  use Ecto.Migration

  def change do
    create table(:products, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :stock, :integer, null: false, default: 0
      add :price, :decimal, precision: 12, scale: 2
      add :status, :string, null: false, default: "AVAILABLE"
      add :created_at, :utc_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :utc_datetime, null: false, default: fragment("NOW()")
    end

    # Índice único para el nombre del producto
    create unique_index(:products, [:name])

    # Constraints para validar datos
    create constraint(:products, :valid_status,
      check: "status IN ('AVAILABLE', 'SOLD_OUT', 'DELETED')"
    )

    create constraint(:products, :positive_price,
      check: "price >= 0"
    )

    create constraint(:products, :positive_stock,
      check: "stock >= 0"
    )
  end
end
