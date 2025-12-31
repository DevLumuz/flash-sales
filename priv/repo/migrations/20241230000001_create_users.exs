# =============================================================================
# Migración: Crear tabla de usuarios
# =============================================================================

defmodule FlashSales.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :status, :string, null: false, default: "ACTIVE"
      add :created_at, :utc_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :utc_datetime, null: false, default: fragment("NOW()")
    end

    # Constraint para validar estados válidos
    create constraint(:users, :valid_status,
      check: "status IN ('ACTIVE', 'DELETED')"
    )
  end
end
