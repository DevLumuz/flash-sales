defmodule FlashSales.Adapters.Redis.CacheRepository do
  @moduledoc """
  Implementación del repositorio de caché usando Redis.

  Este módulo implementa el behaviour `FlashSales.Ports.CacheRepository`
  utilizando Redix como cliente de Redis. Proporciona operaciones atómicas
  para gestionar el stock de productos durante las ventas flash.

  ## Estructura de datos en Redis

  Los productos se almacenan como hashes con la clave `product:{id}`:

      HSET product:550e8400-e29b-41d4-a716-446655440000
           name "iPhone 15"
           stock "100"
           price "999.99"
           status "available"

  ## Operaciones atómicas

  Las operaciones de stock utilizan Lua scripts para garantizar
  atomicidad y evitar condiciones de carrera durante picos de tráfico.

  ## Configuración

  El proceso Redix debe estar registrado con el nombre `:redix`.
  Esto se configura típicamente en el supervisor de la aplicación:

      children = [
        {Redix, name: :redix, host: "localhost", port: 6379}
      ]

  ## Ejemplo de uso

      iex> product = %Product{id: "uuid", name: "iPhone", stock: 100, price: 999.99, status: :available}
      iex> CacheRepository.set_product(product)
      :ok

      iex> CacheRepository.rest_stock_product("uuid", 5)
      :ok

      iex> CacheRepository.get_stock_by_id("uuid")
      {:ok, 95}
  """

  @behaviour FlashSales.Ports.CacheRepository

  alias FlashSales.Domain.Product

  # Prefijo para las claves de productos en Redis
  @product_prefix "product:"

  # Lua script para establecer un producto solo si no existe (SetNX)
  # Retorna 1 si se creó, 0 si ya existía
  @set_product_script """
  local exists = redis.call('EXISTS', KEYS[1])
  if exists == 0 then
    redis.call('HSET', KEYS[1], 'name', ARGV[1], 'stock', ARGV[2], 'price', ARGV[3], 'status', ARGV[4])
    return 1
  else
    redis.call('HSET', KEYS[1], 'name', ARGV[1], 'stock', ARGV[2], 'price', ARGV[3], 'status', ARGV[4])
    return 0
  end
  """

  # Lua script para decrementar stock de forma atómica
  # Retorna:
  #   >= 0: nuevo stock después del decremento
  #   -1: stock insuficiente
  #   -2: producto no existe
  #   -3: campo stock no encontrado
  @rest_stock_script """
  local exists = redis.call('EXISTS', KEYS[1])
  if exists == 0 then return -2 end
  local stock = redis.call('HGET', KEYS[1], 'stock')
  if not stock then return -3 end
  local currentStock = tonumber(stock)
  local qty = tonumber(ARGV[1])
  if currentStock >= qty then
      return redis.call('HINCRBY', KEYS[1], 'stock', -qty)
  end
  return -1
  """

  @doc """
  Establece un producto en el caché de Redis.

  Almacena el producto como un hash en Redis con la clave `product:{id}`.
  Si el producto ya existe, actualiza sus valores.

  ## Parámetros

  - `product` - Estructura `%Product{}` a almacenar

  ## Retorno

  - `:ok` - El producto fue almacenado exitosamente
  - `{:error, reason}` - Error al almacenar el producto

  ## Ejemplo

      iex> product = %Product{id: "uuid", name: "iPhone", stock: 100, price: 999.99, status: :available}
      iex> CacheRepository.set_product(product)
      :ok
  """
  @impl true
  @spec set_product(Product.t()) :: :ok | {:error, term()}
  def set_product(%Product{} = product) do
    key = product_key(product.id)
    status_string = Atom.to_string(product.status)
    
    # Convertir precio a string (manejar enteros, floats y Decimals)
    price_string = case product.price do
      p when is_integer(p) -> Integer.to_string(p)
      p when is_float(p) -> Float.to_string(p)
      %Decimal{} = d -> Decimal.to_string(d)
      nil -> "0"
    end
    
    stock_string = Integer.to_string(product.stock || 0)

    case Redix.command(:redix, [
           "EVAL",
           @set_product_script,
           1,
           key,
           product.name,
           stock_string,
           price_string,
           status_string
         ]) do
      {:ok, _result} ->
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Obtiene un producto completo desde el caché de Redis.

  Recupera todos los campos del hash del producto y los convierte
  a una estructura `%Product{}`.

  ## Parámetros

  - `product_id` - UUID del producto

  ## Retorno

  - `{:ok, product}` - Producto encontrado
  - `{:error, :not_found}` - El producto no existe en caché
  - `{:error, reason}` - Error al obtener el producto

  ## Ejemplo

      iex> CacheRepository.get_product_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Product{id: "550e8400-...", name: "iPhone", stock: 95, ...}}
  """
  @impl true
  @spec get_product_by_id(String.t()) :: {:ok, Product.t()} | {:error, term()}
  def get_product_by_id(product_id) when is_binary(product_id) do
    key = product_key(product_id)

    case Redix.command(:redix, ["HGETALL", key]) do
      {:ok, []} ->
        {:error, :not_found}

      {:ok, fields} ->
        product = parse_product_fields(product_id, fields)
        {:ok, product}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Obtiene el stock actual de un producto desde el caché.

  Operación de solo lectura que obtiene únicamente el campo `stock`
  del hash del producto.

  ## Parámetros

  - `product_id` - UUID del producto

  ## Retorno

  - `{:ok, stock}` - Stock actual del producto (entero >= 0)
  - `{:error, :not_found}` - El producto no existe en caché
  - `{:error, reason}` - Error al obtener el stock

  ## Ejemplo

      iex> CacheRepository.get_stock_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, 95}
  """
  @impl true
  @spec get_stock_by_id(String.t()) :: {:ok, non_neg_integer()} | {:error, term()}
  def get_stock_by_id(product_id) when is_binary(product_id) do
    key = product_key(product_id)

    case Redix.command(:redix, ["HGET", key, "stock"]) do
      {:ok, nil} ->
        {:error, :not_found}

      {:ok, stock_string} ->
        {:ok, String.to_integer(stock_string)}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Reduce el stock de un producto de forma atómica.

  Utiliza un Lua script para garantizar que la verificación y
  el decremento del stock sean atómicos, evitando condiciones
  de carrera durante ventas flash de alto tráfico.

  ## Parámetros

  - `product_id` - UUID del producto
  - `quantity` - Cantidad a restar del stock (debe ser positivo)

  ## Retorno

  - `:ok` - El stock fue reducido exitosamente
  - `{:error, :not_found}` - El producto no existe en caché
  - `{:error, :insufficient_stock}` - Stock insuficiente para la cantidad solicitada
  - `{:error, :stock_field_not_found}` - El campo stock no existe en el hash
  - `{:error, reason}` - Error al reducir el stock

  ## Ejemplo

      iex> CacheRepository.rest_stock_product("550e8400-e29b-41d4-a716-446655440000", 5)
      :ok

  ## Comportamiento del Lua script

  El script verifica:
  1. Que el producto exista (EXISTS)
  2. Que el campo stock exista (HGET)
  3. Que el stock actual sea >= cantidad solicitada
  4. Si todo es válido, decrementa atómicamente con HINCRBY
  """
  @impl true
  @spec rest_stock_product(String.t(), pos_integer()) :: :ok | {:error, term()}
  def rest_stock_product(product_id, quantity)
      when is_binary(product_id) and is_integer(quantity) and quantity > 0 do
    key = product_key(product_id)

    case Redix.command(:redix, ["EVAL", @rest_stock_script, 1, key, quantity]) do
      {:ok, result} when result >= 0 ->
        :ok

      {:ok, -1} ->
        {:error, :insufficient_stock}

      {:ok, -2} ->
        {:error, :not_found}

      {:ok, -3} ->
        {:error, :stock_field_not_found}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Incrementa el stock de un producto de forma atómica.

  Se utiliza principalmente para operaciones de rollback cuando
  una orden falla después de haber decrementado el stock en caché.
  Usa HINCRBY para incrementar atómicamente.

  ## Parámetros

  - `product_id` - UUID del producto
  - `quantity` - Cantidad a sumar al stock (debe ser positivo)

  ## Retorno

  - `:ok` - El stock fue incrementado exitosamente
  - `{:error, :not_found}` - El producto no existe en caché
  - `{:error, reason}` - Error al incrementar el stock

  ## Ejemplo

      iex> # Rollback después de una orden fallida
      iex> CacheRepository.sum_stock_product("550e8400-e29b-41d4-a716-446655440000", 5)
      :ok
  """
  @impl true
  @spec sum_stock_product(String.t(), pos_integer()) :: :ok | {:error, term()}
  def sum_stock_product(product_id, quantity)
      when is_binary(product_id) and is_integer(quantity) and quantity > 0 do
    key = product_key(product_id)

    # Primero verificamos que el producto exista
    case Redix.command(:redix, ["EXISTS", key]) do
      {:ok, 0} ->
        {:error, :not_found}

      {:ok, 1} ->
        case Redix.command(:redix, ["HINCRBY", key, "stock", quantity]) do
          {:ok, _new_stock} ->
            :ok

          {:error, reason} ->
            {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  # ============================================================================
  # Funciones privadas auxiliares
  # ============================================================================

  # Genera la clave de Redis para un producto
  @spec product_key(String.t()) :: String.t()
  defp product_key(product_id), do: @product_prefix <> product_id

  # Parsea los campos del hash de Redis a una estructura Product
  @spec parse_product_fields(String.t(), list()) :: Product.t()
  defp parse_product_fields(product_id, fields) do
    # HGETALL retorna una lista plana: ["field1", "value1", "field2", "value2", ...]
    fields_map =
      fields
      |> Enum.chunk_every(2)
      |> Enum.map(fn [key, value] -> {key, value} end)
      |> Map.new()

    %Product{
      id: product_id,
      name: Map.get(fields_map, "name"),
      stock: parse_integer(Map.get(fields_map, "stock"), 0),
      price: parse_float(Map.get(fields_map, "price"), 0.0),
      status: parse_status(Map.get(fields_map, "status"))
    }
  end

  # Parsea un string a entero con valor por defecto
  @spec parse_integer(String.t() | nil, integer()) :: integer()
  defp parse_integer(nil, default), do: default

  defp parse_integer(string, default) when is_binary(string) do
    case Integer.parse(string) do
      {value, _} -> value
      :error -> default
    end
  end

  # Parsea un string a float con valor por defecto
  @spec parse_float(String.t() | nil, float()) :: float()
  defp parse_float(nil, default), do: default

  defp parse_float(string, default) when is_binary(string) do
    case Float.parse(string) do
      {value, _} -> value
      :error -> default
    end
  end

  # Parsea el status de string a atom
  @spec parse_status(String.t() | nil) :: Product.status()
  defp parse_status("available"), do: :available
  defp parse_status("sold_out"), do: :sold_out
  defp parse_status("deleted"), do: :deleted
  defp parse_status(_), do: :available
end
