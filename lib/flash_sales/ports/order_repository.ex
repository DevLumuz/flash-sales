defmodule FlashSales.Ports.OrderRepository do
  @moduledoc """
  Behaviour que define el contrato para el repositorio de órdenes.

  Este módulo establece las operaciones necesarias para gestionar
  órdenes de compra en el sistema de flash sales. Las órdenes siguen
  un ciclo de vida: PENDING → CONFIRMED | FAILED.

  ## Estados de una orden

  - `PENDING` - Orden creada, esperando procesamiento
  - `CONFIRMED` - Orden procesada exitosamente
  - `FAILED` - Orden falló durante el procesamiento

  ## Funciones requeridas

  - `create/1` - Crea una nueva orden
  - `get_by_id/1` - Obtiene una orden por su ID
  - `update/1` - Actualiza una orden existente
  - `set_status/2` - Cambia el estado de una orden

  ## Ejemplo de implementación

      defmodule FlashSales.Adapters.PostgresOrderRepository do
        @behaviour FlashSales.Ports.OrderRepository

        @impl true
        def create(order), do: # implementación
      end
  """

  alias FlashSales.Domain.Order

  @doc """
  Crea una nueva orden en el repositorio.

  La orden se crea inicialmente con estado PENDING y será procesada
  de forma asíncrona por los workers.

  ## Parámetros

  - `order` - Estructura `%Order{}` con los datos de la orden

  ## Retorno

  - `:ok` - La orden fue creada exitosamente
  - `{:error, reason}` - Error al crear la orden

  ## Ejemplo

      iex> order = %Order{
      ...>   id: uuid,
      ...>   product_id: product_uuid,
      ...>   user_id: user_uuid,
      ...>   quantity: 2,
      ...>   status: "PENDING"
      ...> }
      iex> OrderRepository.create(order)
      :ok
  """
  @callback create(order :: Order.t()) :: :ok | {:error, term()}

  @doc """
  Obtiene una orden por su identificador único.

  ## Parámetros

  - `order_id` - UUID de la orden a buscar

  ## Retorno

  - `{:ok, order}` - Orden encontrada
  - `{:error, :not_found}` - La orden no existe
  - `{:error, reason}` - Error al buscar la orden

  ## Ejemplo

      iex> OrderRepository.get_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Order{id: "550e8400-e29b-41d4-a716-446655440000", status: "PENDING", ...}}
  """
  @callback get_by_id(order_id :: String.t()) :: {:ok, Order.t()} | {:error, term()}

  @doc """
  Actualiza una orden existente en el repositorio.

  Permite actualizar todos los campos de la orden excepto el ID
  y created_at. Útil para actualizar múltiples campos a la vez.

  ## Parámetros

  - `order` - Estructura `%Order{}` con los datos actualizados

  ## Retorno

  - `:ok` - La orden fue actualizada exitosamente
  - `{:error, :not_found}` - La orden no existe
  - `{:error, reason}` - Error al actualizar la orden

  ## Ejemplo

      iex> order = %Order{id: uuid, status: "CONFIRMED", ...}
      iex> OrderRepository.update(order)
      :ok
  """
  @callback update(order :: Order.t()) :: :ok | {:error, term()}

  @doc """
  Cambia el estado de una orden.

  Operación optimizada para cambiar únicamente el estado de una orden
  sin necesidad de cargar y actualizar toda la estructura.

  ## Parámetros

  - `order_id` - UUID de la orden
  - `status` - Nuevo estado ("PENDING", "CONFIRMED", "FAILED")

  ## Retorno

  - `:ok` - El estado fue actualizado exitosamente
  - `{:error, :not_found}` - La orden no existe
  - `{:error, :invalid_status}` - Estado inválido
  - `{:error, reason}` - Error al actualizar el estado

  ## Ejemplo

      iex> OrderRepository.set_status("550e8400-e29b-41d4-a716-446655440000", "CONFIRMED")
      :ok
  """
  @callback set_status(order_id :: String.t(), status :: String.t()) :: :ok | {:error, term()}
end
