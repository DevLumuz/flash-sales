defmodule FlashSales.Ports.ProductRepository do
  @moduledoc """
  Behaviour que define el contrato para el repositorio de productos.

  Este módulo establece las operaciones CRUD necesarias para gestionar
  productos en el sistema de flash sales. Las implementaciones concretas
  pueden usar PostgreSQL, memoria, o cualquier otro almacenamiento.

  ## Funciones requeridas

  - `save/1` - Guarda un nuevo producto
  - `get_by_id/1` - Obtiene un producto por su ID
  - `update/1` - Actualiza un producto existente
  - `delete/1` - Elimina un producto (soft delete cambiando status a DELETED)
  - `rest_stock_product/2` - Reduce el stock de un producto

  ## Ejemplo de implementación

      defmodule FlashSales.Adapters.PostgresProductRepository do
        @behaviour FlashSales.Ports.ProductRepository

        @impl true
        def save(product), do: # implementación
      end
  """

  alias FlashSales.Domain.Product

  @doc """
  Guarda un nuevo producto en el repositorio.

  ## Parámetros

  - `product` - Estructura `%Product{}` con los datos del producto a guardar

  ## Retorno

  - `:ok` - El producto fue guardado exitosamente
  - `{:error, reason}` - Error al guardar el producto

  ## Ejemplo

      iex> product = %Product{id: uuid, name: "iPhone", price: 999.99, stock: 100}
      iex> ProductRepository.save(product)
      :ok
  """
  @callback save(product :: Product.t()) :: :ok | {:error, term()}

  @doc """
  Obtiene un producto por su identificador único.

  ## Parámetros

  - `product_id` - UUID del producto a buscar

  ## Retorno

  - `{:ok, product}` - Producto encontrado
  - `{:error, :not_found}` - El producto no existe
  - `{:error, reason}` - Error al buscar el producto

  ## Ejemplo

      iex> ProductRepository.get_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Product{id: "550e8400-e29b-41d4-a716-446655440000", name: "iPhone", ...}}
  """
  @callback get_by_id(product_id :: String.t()) :: {:ok, Product.t()} | {:error, term()}

  @doc """
  Actualiza un producto existente en el repositorio.

  El producto debe existir previamente. Se actualizan todos los campos
  excepto el ID y created_at.

  ## Parámetros

  - `product` - Estructura `%Product{}` con los datos actualizados

  ## Retorno

  - `:ok` - El producto fue actualizado exitosamente
  - `{:error, :not_found}` - El producto no existe
  - `{:error, reason}` - Error al actualizar el producto

  ## Ejemplo

      iex> product = %Product{id: uuid, name: "iPhone Pro", price: 1099.99, stock: 50}
      iex> ProductRepository.update(product)
      :ok
  """
  @callback update(product :: Product.t()) :: :ok | {:error, term()}

  @doc """
  Elimina un producto del repositorio.

  Realiza un soft delete cambiando el status del producto a 'DELETED'.
  El producto permanece en la base de datos pero no estará disponible
  para operaciones de venta.

  ## Parámetros

  - `product_id` - UUID del producto a eliminar

  ## Retorno

  - `:ok` - El producto fue eliminado exitosamente
  - `{:error, :not_found}` - El producto no existe
  - `{:error, reason}` - Error al eliminar el producto

  ## Ejemplo

      iex> ProductRepository.delete("550e8400-e29b-41d4-a716-446655440000")
      :ok
  """
  @callback delete(product_id :: String.t()) :: :ok | {:error, term()}

  @doc """
  Reduce el stock de un producto.

  Esta operación debe ser atómica para evitar condiciones de carrera
  en escenarios de alta concurrencia. Utiliza SELECT FOR UPDATE o
  mecanismos similares para garantizar consistencia.

  ## Parámetros

  - `product_id` - UUID del producto
  - `quantity` - Cantidad a restar del stock (debe ser positivo)

  ## Retorno

  - `:ok` - El stock fue reducido exitosamente
  - `{:error, :not_found}` - El producto no existe
  - `{:error, :insufficient_stock}` - Stock insuficiente para la operación
  - `{:error, reason}` - Error al reducir el stock

  ## Ejemplo

      iex> ProductRepository.rest_stock_product("550e8400-e29b-41d4-a716-446655440000", 5)
      :ok
  """
  @callback rest_stock_product(product_id :: String.t(), quantity :: pos_integer()) ::
              :ok | {:error, term()}
end
