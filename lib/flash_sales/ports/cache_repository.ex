defmodule FlashSales.Ports.CacheRepository do
  @moduledoc """
  Behaviour que define el contrato para el repositorio de caché.

  Este módulo establece las operaciones necesarias para gestionar
  el caché de productos en Redis. El caché es fundamental para el
  rendimiento del sistema de flash sales, permitiendo operaciones
  atómicas de stock sin acceder a la base de datos.

  ## Propósito

  - Almacenar catálogo de productos para acceso rápido
  - Operaciones atómicas de stock usando Lua scripts
  - Reducir carga en PostgreSQL durante picos de tráfico

  ## Funciones requeridas

  - `set_product/1` - Establece un producto en caché
  - `get_product_by_id/1` - Obtiene un producto del caché
  - `get_stock_by_id/1` - Obtiene solo el stock de un producto
  - `rest_stock_product/2` - Reduce stock atómicamente
  - `sum_stock_product/2` - Incrementa stock (rollback)

  ## Operaciones atómicas

  Las operaciones de stock (`rest_stock_product` y `sum_stock_product`)
  deben implementarse usando Lua scripts en Redis para garantizar
  atomicidad y evitar condiciones de carrera.

  ## Ejemplo de implementación

      defmodule FlashSales.Adapters.RedisCacheRepository do
        @behaviour FlashSales.Ports.CacheRepository

        @impl true
        def set_product(product), do: # implementación con Redix
      end
  """

  alias FlashSales.Domain.Product

  @doc """
  Establece un producto en el caché.

  Almacena toda la información del producto incluyendo su stock actual.
  Se utiliza para sincronizar el caché con la base de datos.

  ## Parámetros

  - `product` - Estructura `%Product{}` a almacenar en caché

  ## Retorno

  - `:ok` - El producto fue almacenado exitosamente
  - `{:error, reason}` - Error al almacenar el producto

  ## Ejemplo

      iex> product = %Product{id: uuid, name: "iPhone", stock: 100, ...}
      iex> CacheRepository.set_product(product)
      :ok
  """
  @callback set_product(product :: Product.t()) :: :ok | {:error, term()}

  @doc """
  Reduce el stock de un producto de forma atómica.

  Esta es la operación crítica del sistema de flash sales. Debe
  implementarse usando Lua scripts para garantizar que:

  1. La lectura y escritura sean atómicas
  2. No se permita stock negativo
  3. Se retorne error si el stock es insuficiente

  ## Parámetros

  - `product_id` - UUID del producto
  - `quantity` - Cantidad a restar del stock (debe ser positivo)

  ## Retorno

  - `:ok` - El stock fue reducido exitosamente
  - `{:error, :not_found}` - El producto no existe en caché
  - `{:error, :insufficient_stock}` - Stock insuficiente
  - `{:error, reason}` - Error al reducir el stock

  ## Ejemplo

      iex> CacheRepository.rest_stock_product("550e8400-e29b-41d4-a716-446655440000", 5)
      :ok

  ## Script Lua sugerido

      local stock = redis.call('HGET', KEYS[1], 'stock')
      if not stock then return -1 end
      if tonumber(stock) < tonumber(ARGV[1]) then return 0 end
      redis.call('HINCRBY', KEYS[1], 'stock', -tonumber(ARGV[1]))
      return 1
  """
  @callback rest_stock_product(product_id :: String.t(), quantity :: pos_integer()) ::
              :ok | {:error, term()}

  @doc """
  Obtiene el stock actual de un producto desde el caché.

  Operación de solo lectura para consultar el stock disponible
  sin cargar toda la información del producto.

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
  @callback get_stock_by_id(product_id :: String.t()) :: {:ok, non_neg_integer()} | {:error, term()}

  @doc """
  Obtiene un producto completo desde el caché.

  Recupera toda la información del producto almacenada en caché,
  incluyendo nombre, precio, stock y estado.

  ## Parámetros

  - `product_id` - UUID del producto

  ## Retorno

  - `{:ok, product}` - Producto encontrado en caché
  - `{:error, :not_found}` - El producto no existe en caché
  - `{:error, reason}` - Error al obtener el producto

  ## Ejemplo

      iex> CacheRepository.get_product_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Product{id: "550e8400-...", name: "iPhone", stock: 95, ...}}
  """
  @callback get_product_by_id(product_id :: String.t()) :: {:ok, Product.t()} | {:error, term()}

  @doc """
  Incrementa el stock de un producto de forma atómica.

  Se utiliza principalmente para operaciones de rollback cuando
  una orden falla después de haber decrementado el stock en caché.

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
  @callback sum_stock_product(product_id :: String.t(), quantity :: pos_integer()) ::
              :ok | {:error, term()}
end
