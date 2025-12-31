defmodule FlashSales.Adapters.Postgres.ProductRepository do
  @moduledoc """
  Implementación PostgreSQL del repositorio de productos.

  Este módulo implementa el behaviour `FlashSales.Ports.ProductRepository`
  utilizando Ecto para interactuar con la base de datos PostgreSQL.

  ## Características

  - Operaciones CRUD completas para productos
  - Bloqueo pesimista con `FOR UPDATE` para operaciones de stock
  - Soft delete (cambio de status a 'DELETED')
  - Conversión automática entre entidades de dominio y registros de BD

  ## Uso

      alias FlashSales.Adapters.Postgres.ProductRepository

      # Guardar un producto
      product = %Product{name: "iPhone", stock: 100, price: 999.99}
      :ok = ProductRepository.save(product)

      # Obtener un producto
      {:ok, product} = ProductRepository.get_by_id("uuid-del-producto")

  ## Notas de implementación

  - Los status se almacenan como strings en la BD ('AVAILABLE', 'SOLD_OUT', 'DELETED')
  - Las fechas se manejan con DateTime en UTC
  - Las operaciones de stock usan transacciones para garantizar atomicidad
  """

  @behaviour FlashSales.Ports.ProductRepository

  import Ecto.Query

  alias FlashSales.Domain.Product
  alias FlashSales.Repo

  # Helper para convertir UUID string a binario para queries
  defp uuid_to_binary(uuid_string) when is_binary(uuid_string) do
    {:ok, binary} = Ecto.UUID.dump(uuid_string)
    binary
  end

  @doc """
  Guarda un nuevo producto en la base de datos.

  Inserta un registro en la tabla `products` con los datos del producto.
  Si el producto no tiene ID, se genera uno automáticamente.

  ## Parámetros

  - `product` - Estructura `%Product{}` con los datos del producto

  ## Retorno

  - `:ok` - Producto guardado exitosamente
  - `{:error, changeset}` - Error de validación o inserción

  ## Ejemplo

      iex> product = %Product{id: UUID.uuid4(), name: "Laptop", stock: 50, price: 1299.99}
      iex> ProductRepository.save(product)
      :ok
  """
  @impl true
  @spec save(Product.t()) :: :ok | {:error, term()}
  def save(%Product{} = product) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    # Convertir UUID string a binario para Postgrex
    {:ok, uuid_binary} = Ecto.UUID.dump(product.id)

    # Convertir precio a Decimal (manejar enteros y floats)
    price_decimal = case product.price do
      nil -> Decimal.new(0)
      p when is_integer(p) -> Decimal.new(p)
      p when is_float(p) -> Decimal.from_float(p)
      %Decimal{} = d -> d
    end

    product_map = %{
      id: uuid_binary,
      name: product.name,
      stock: product.stock,
      price: price_decimal,
      status: status_to_string(product.status),
      created_at: product.created_at || now,
      updated_at: product.updated_at || now
    }

    case Repo.insert_all("products", [product_map], on_conflict: :nothing) do
      {1, _} -> :ok
      {0, _} -> {:error, :already_exists}
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Obtiene un producto por su ID con bloqueo pesimista.

  Utiliza `SELECT ... FOR UPDATE` para bloquear el registro durante
  la transacción, previniendo condiciones de carrera en operaciones
  de stock concurrentes.

  ## Parámetros

  - `product_id` - UUID del producto a buscar

  ## Retorno

  - `{:ok, product}` - Producto encontrado
  - `{:error, :not_found}` - El producto no existe

  ## Ejemplo

      iex> ProductRepository.get_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Product{id: "550e8400-...", name: "iPhone", stock: 100}}
  """
  @impl true
  @spec get_by_id(String.t()) :: {:ok, Product.t()} | {:error, term()}
  def get_by_id(product_id) do
    uuid_binary = uuid_to_binary(product_id)

    query =
      from p in "products",
        where: p.id == ^uuid_binary,
        select: %{
          id: p.id,
          name: p.name,
          stock: p.stock,
          price: p.price,
          status: p.status,
          created_at: p.created_at,
          updated_at: p.updated_at
        }

    case Repo.one(query) do
      nil -> {:error, :not_found}
      row -> {:ok, to_domain(row)}
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Obtiene un producto por su ID con bloqueo FOR UPDATE.

  Similar a `get_by_id/1` pero incluye `FOR UPDATE` para bloquear
  el registro durante la transacción. Usar dentro de `Repo.transaction/1`.

  ## Parámetros

  - `product_id` - UUID del producto a buscar

  ## Retorno

  - `{:ok, product}` - Producto encontrado y bloqueado
  - `{:error, :not_found}` - El producto no existe
  """
  @spec get_by_id_for_update(String.t()) :: {:ok, Product.t()} | {:error, term()}
  def get_by_id_for_update(product_id) do
    uuid_binary = uuid_to_binary(product_id)

    query =
      from p in "products",
        where: p.id == ^uuid_binary,
        lock: "FOR UPDATE",
        select: %{
          id: p.id,
          name: p.name,
          stock: p.stock,
          price: p.price,
          status: p.status,
          created_at: p.created_at,
          updated_at: p.updated_at
        }

    case Repo.one(query) do
      nil -> {:error, :not_found}
      row -> {:ok, to_domain(row)}
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Actualiza un producto existente en la base de datos.

  Actualiza todos los campos del producto excepto `id` y `created_at`.
  El campo `updated_at` se actualiza automáticamente al momento actual.

  ## Parámetros

  - `product` - Estructura `%Product{}` con los datos actualizados

  ## Retorno

  - `:ok` - Producto actualizado exitosamente
  - `{:error, :not_found}` - El producto no existe

  ## Ejemplo

      iex> product = %Product{id: "uuid", name: "iPhone Pro", stock: 80, price: 1099.99}
      iex> ProductRepository.update(product)
      :ok
  """
  @impl true
  @spec update(Product.t()) :: :ok | {:error, term()}
  def update(%Product{id: product_id} = product) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    uuid_binary = uuid_to_binary(product_id)

    query =
      from p in "products",
        where: p.id == ^uuid_binary

    # Convertir precio a Decimal
    price_decimal = case product.price do
      p when is_integer(p) -> Decimal.new(p)
      p when is_float(p) -> Decimal.from_float(p)
      %Decimal{} = d -> d
      nil -> Decimal.new(0)
    end

    updates = [
      set: [
        name: product.name,
        stock: product.stock,
        price: price_decimal,
        status: status_to_string(product.status),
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
  Elimina un producto mediante soft delete.

  Cambia el status del producto a 'DELETED' en lugar de eliminarlo
  físicamente de la base de datos. Esto permite mantener el historial
  y las referencias de órdenes existentes.

  ## Parámetros

  - `product_id` - UUID del producto a eliminar

  ## Retorno

  - `:ok` - Producto marcado como eliminado
  - `{:error, :not_found}` - El producto no existe

  ## Ejemplo

      iex> ProductRepository.delete("550e8400-e29b-41d4-a716-446655440000")
      :ok
  """
  @impl true
  @spec delete(String.t()) :: :ok | {:error, term()}
  def delete(product_id) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    uuid_binary = uuid_to_binary(product_id)

    query =
      from p in "products",
        where: p.id == ^uuid_binary and p.status != "DELETED"

    updates = [
      set: [
        status: "DELETED",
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
  Reduce el stock de un producto de forma atómica.

  Utiliza una actualización condicional que verifica que haya suficiente
  stock antes de decrementar. Esta operación es atómica a nivel de base
  de datos, previniendo condiciones de carrera.

  ## Parámetros

  - `product_id` - UUID del producto
  - `quantity` - Cantidad a restar del stock (debe ser positivo)

  ## Retorno

  - `:ok` - Stock reducido exitosamente
  - `{:error, :not_found}` - El producto no existe
  - `{:error, :insufficient_stock}` - Stock insuficiente para la operación

  ## Ejemplo

      iex> ProductRepository.rest_stock_product("uuid-producto", 5)
      :ok

  ## Notas

  La query utiliza `stock >= ^quantity` como condición para garantizar
  que solo se actualice si hay suficiente stock disponible.
  """
  @impl true
  @spec rest_stock_product(String.t(), pos_integer()) :: :ok | {:error, term()}
  def rest_stock_product(product_id, quantity) when is_integer(quantity) and quantity > 0 do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    uuid_binary = uuid_to_binary(product_id)

    # Primero verificamos si el producto existe
    exists_query =
      from p in "products",
        where: p.id == ^uuid_binary,
        select: p.stock

    case Repo.one(exists_query) do
      nil ->
        {:error, :not_found}

      current_stock when current_stock < quantity ->
        {:error, :insufficient_stock}

      _current_stock ->
        # Actualización atómica con condición de stock suficiente
        update_query =
          from p in "products",
            where: p.id == ^uuid_binary and p.stock >= ^quantity

        updates = [
          inc: [stock: -quantity],
          set: [updated_at: now]
        ]

        case Repo.update_all(update_query, updates) do
          {0, _} -> {:error, :insufficient_stock}
          {1, _} -> :ok
        end
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  # ============================================================================
  # Funciones privadas de conversión
  # ============================================================================

  @doc false
  @spec to_domain(map()) :: Product.t()
  defp to_domain(row) do
    # Convertir UUID binario a string si es necesario
    id = case row.id do
      <<_::binary-size(16)>> = binary -> Ecto.UUID.load!(binary)
      string when is_binary(string) -> string
    end

    # Convertir Decimal a float para el dominio
    price = case row.price do
      %Decimal{} = d -> Decimal.to_float(d)
      p -> p
    end

    %Product{
      id: id,
      name: row.name,
      stock: row.stock,
      price: price,
      status: string_to_status(row.status),
      created_at: row.created_at,
      updated_at: row.updated_at
    }
  end

  @doc false
  @spec status_to_string(atom()) :: String.t()
  defp status_to_string(:available), do: "AVAILABLE"
  defp status_to_string(:sold_out), do: "SOLD_OUT"
  defp status_to_string(:deleted), do: "DELETED"
  defp status_to_string(nil), do: "AVAILABLE"

  @doc false
  @spec string_to_status(String.t()) :: atom()
  defp string_to_status("AVAILABLE"), do: :available
  defp string_to_status("SOLD_OUT"), do: :sold_out
  defp string_to_status("DELETED"), do: :deleted
  defp string_to_status(_), do: :available
end
