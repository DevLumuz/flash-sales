defmodule FlashSales.Adapters.Postgres.OrderRepository do
  @moduledoc """
  Implementación PostgreSQL del repositorio de órdenes.

  Este módulo implementa el behaviour `FlashSales.Ports.OrderRepository`
  utilizando Ecto para interactuar con la base de datos PostgreSQL.

  ## Características

  - Operaciones CRUD completas para órdenes
  - Gestión del ciclo de vida de estados (PENDING → CONFIRMED | FAILED)
  - Conversión automática entre entidades de dominio y registros de BD

  ## Ciclo de vida de una orden

  1. `create/1` - Crea la orden con estado PENDING
  2. Worker procesa la orden de forma asíncrona
  3. `set_status/2` - Actualiza a CONFIRMED o FAILED según resultado

  ## Uso

      alias FlashSales.Adapters.Postgres.OrderRepository

      # Crear una orden
      order = %Order{
        id: UUID.uuid4(),
        product_id: "uuid-producto",
        user_id: "uuid-usuario",
        quantity: 2,
        status: :pending
      }
      :ok = OrderRepository.create(order)

      # Confirmar la orden
      :ok = OrderRepository.set_status(order.id, "CONFIRMED")

  ## Notas de implementación

  - Los status se almacenan como strings en la BD ('PENDING', 'CONFIRMED', 'FAILED')
  - Las fechas se manejan con DateTime en UTC
  - Las operaciones son idempotentes cuando es posible
  """

  @behaviour FlashSales.Ports.OrderRepository

  import Ecto.Query

  alias FlashSales.Domain.Order
  alias FlashSales.Repo

  # Estados válidos para una orden
  @valid_statuses ["PENDING", "CONFIRMED", "FAILED"]

  # Helper para convertir UUID string a binario para queries
  defp uuid_to_binary(uuid_string) when is_binary(uuid_string) do
    {:ok, binary} = Ecto.UUID.dump(uuid_string)
    binary
  end

  @doc """
  Crea una nueva orden en la base de datos.

  Inserta un registro en la tabla `orders` con los datos de la orden.
  La orden se crea típicamente con estado PENDING para ser procesada
  de forma asíncrona por los workers.

  ## Parámetros

  - `order` - Estructura `%Order{}` con los datos de la orden

  ## Retorno

  - `:ok` - Orden creada exitosamente
  - `{:error, reason}` - Error al crear la orden

  ## Ejemplo

      iex> order = %Order{
      ...>   id: UUID.uuid4(),
      ...>   product_id: "uuid-producto",
      ...>   user_id: "uuid-usuario",
      ...>   quantity: 2,
      ...>   status: :pending
      ...> }
      iex> OrderRepository.create(order)
      :ok
  """
  @impl true
  @spec create(Order.t()) :: :ok | {:error, term()}
  def create(%Order{} = order) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    order_map = %{
      id: uuid_to_binary(order.id),
      product_id: uuid_to_binary(order.product_id),
      user_id: uuid_to_binary(order.user_id),
      quantity: order.quantity,
      status: status_to_string(order.status),
      created_at: order.created_at || now,
      updated_at: order.updated_at || now
    }

    case Repo.insert_all("orders", [order_map], on_conflict: :nothing) do
      {1, _} -> :ok
      {0, _} -> {:error, :already_exists}
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Obtiene una orden por su ID.

  Busca la orden en la base de datos y la convierte a la estructura
  de dominio correspondiente.

  ## Parámetros

  - `order_id` - UUID de la orden a buscar

  ## Retorno

  - `{:ok, order}` - Orden encontrada
  - `{:error, :not_found}` - La orden no existe

  ## Ejemplo

      iex> OrderRepository.get_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Order{id: "550e8400-...", status: :pending, quantity: 2}}
  """
  @impl true
  @spec get_by_id(String.t()) :: {:ok, Order.t()} | {:error, term()}
  def get_by_id(order_id) do
    uuid_binary = uuid_to_binary(order_id)
    
    query =
      from o in "orders",
        where: o.id == ^uuid_binary,
        select: %{
          id: o.id,
          product_id: o.product_id,
          user_id: o.user_id,
          quantity: o.quantity,
          status: o.status,
          created_at: o.created_at,
          updated_at: o.updated_at
        }

    case Repo.one(query) do
      nil -> {:error, :not_found}
      row -> {:ok, to_domain(row)}
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Actualiza una orden existente en la base de datos.

  Actualiza todos los campos de la orden excepto `id` y `created_at`.
  El campo `updated_at` se actualiza automáticamente al momento actual.

  ## Parámetros

  - `order` - Estructura `%Order{}` con los datos actualizados

  ## Retorno

  - `:ok` - Orden actualizada exitosamente
  - `{:error, :not_found}` - La orden no existe

  ## Ejemplo

      iex> order = %Order{id: "uuid", status: :confirmed, quantity: 2}
      iex> OrderRepository.update(order)
      :ok
  """
  @impl true
  @spec update(Order.t()) :: :ok | {:error, term()}
  def update(%Order{id: order_id} = order) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    uuid_binary = uuid_to_binary(order_id)

    query =
      from o in "orders",
        where: o.id == ^uuid_binary

    updates = [
      set: [
        product_id: uuid_to_binary(order.product_id),
        user_id: uuid_to_binary(order.user_id),
        quantity: order.quantity,
        status: status_to_string(order.status),
        updated_at: now
      ]
    ]

    case Repo.update_all(query, updates) do
      {0, _} -> {:error, :not_found}
      {1, _} -> :ok
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Cambia el estado de una orden.

  Operación optimizada para actualizar únicamente el campo `status`
  de una orden sin necesidad de cargar toda la estructura.

  ## Parámetros

  - `order_id` - UUID de la orden
  - `status` - Nuevo estado ("PENDING", "CONFIRMED", "FAILED")

  ## Retorno

  - `:ok` - Estado actualizado exitosamente
  - `{:error, :not_found}` - La orden no existe
  - `{:error, :invalid_status}` - El estado proporcionado no es válido

  ## Estados válidos

  - `"PENDING"` - Orden pendiente de procesamiento
  - `"CONFIRMED"` - Orden confirmada exitosamente
  - `"FAILED"` - Orden fallida

  ## Ejemplo

      iex> OrderRepository.set_status("550e8400-e29b-41d4-a716-446655440000", "CONFIRMED")
      :ok

      iex> OrderRepository.set_status("uuid", "INVALID")
      {:error, :invalid_status}
  """
  @impl true
  @spec set_status(String.t(), String.t()) :: :ok | {:error, term()}
  def set_status(order_id, status) when status in @valid_statuses do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    uuid_binary = uuid_to_binary(order_id)

    query =
      from o in "orders",
        where: o.id == ^uuid_binary

    updates = [
      set: [
        status: status,
        updated_at: now
      ]
    ]

    case Repo.update_all(query, updates) do
      {0, _} -> {:error, :not_found}
      {1, _} -> :ok
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  def set_status(_order_id, _status) do
    {:error, :invalid_status}
  end

  # ============================================================================
  # Funciones privadas de conversión
  # ============================================================================

  @doc false
  @spec to_domain(map()) :: Order.t()
  defp to_domain(row) do
    # Convertir UUIDs binarios a strings
    id = case row.id do
      <<_::binary-size(16)>> = binary -> Ecto.UUID.load!(binary)
      string when is_binary(string) -> string
    end
    
    product_id = case row.product_id do
      <<_::binary-size(16)>> = binary -> Ecto.UUID.load!(binary)
      string when is_binary(string) -> string
    end
    
    user_id = case row.user_id do
      <<_::binary-size(16)>> = binary -> Ecto.UUID.load!(binary)
      string when is_binary(string) -> string
    end
    
    %Order{
      id: id,
      product_id: product_id,
      user_id: user_id,
      quantity: row.quantity,
      status: string_to_status(row.status),
      created_at: row.created_at,
      updated_at: row.updated_at
    }
  end

  @doc false
  @spec status_to_string(atom()) :: String.t()
  defp status_to_string(:pending), do: "PENDING"
  defp status_to_string(:confirmed), do: "CONFIRMED"
  defp status_to_string(:failed), do: "FAILED"
  defp status_to_string(nil), do: "PENDING"

  @doc false
  @spec string_to_status(String.t()) :: atom()
  defp string_to_status("PENDING"), do: :pending
  defp string_to_status("CONFIRMED"), do: :confirmed
  defp string_to_status("FAILED"), do: :failed
  defp string_to_status(_), do: :pending
end
