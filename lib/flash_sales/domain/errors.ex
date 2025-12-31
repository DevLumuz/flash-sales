defmodule FlashSales.Domain.Errors do
  @moduledoc """
  Módulo que define los errores de dominio del sistema de ventas flash.

  Este módulo centraliza todos los errores de negocio que pueden ocurrir
  durante las operaciones del sistema. Los errores se representan como
  átomos para facilitar el pattern matching.

  ## Tipos de errores

  ### Errores de producto
  - `:product_not_found` - El producto no existe en la base de datos
  - `:product_exists` - El producto ya existe (al intentar crear uno duplicado)
  - `:insufficient_stock` - No hay suficiente stock para la operación

  ### Errores de caché
  - `:product_not_found_in_cache` - El producto no está en Redis
  - `:stock_field_not_found` - El campo de stock no existe en caché

  ## Uso

      case result do
        {:error, :product_not_found} ->
          # Manejar producto no encontrado
        {:error, :insufficient_stock} ->
          # Manejar stock insuficiente
        {:ok, product} ->
          # Operación exitosa
      end
  """

  @typedoc """
  Errores relacionados con productos.
  """
  @type product_error ::
          :product_not_found
          | :product_not_exists
          | :product_exists
          | :insufficient_stock

  @typedoc """
  Errores relacionados con la caché de Redis.
  """
  @type cache_error ::
          :product_not_found_in_cache
          | :stock_field_not_found

  @typedoc """
  Errores relacionados con órdenes.
  """
  @type order_error ::
          :order_not_found
          | :order_already_processed
          | :invalid_order_status

  @typedoc """
  Errores relacionados con usuarios.
  """
  @type user_error ::
          :user_not_found
          | :user_inactive
          | :user_banned
          | :invalid_credentials

  @typedoc """
  Todos los errores de dominio posibles.
  """
  @type t ::
          product_error()
          | cache_error()
          | order_error()
          | user_error()

  # ============================================================================
  # Errores de Producto
  # ============================================================================

  @doc """
  Error cuando el producto no se encuentra en la base de datos.
  """
  @spec product_not_found() :: {:error, :product_not_found}
  def product_not_found, do: {:error, :product_not_found}

  @doc """
  Error cuando el producto no existe (alias de product_not_found).
  """
  @spec product_not_exists() :: {:error, :product_not_exists}
  def product_not_exists, do: {:error, :product_not_exists}

  @doc """
  Error cuando no hay suficiente stock para la operación solicitada.
  """
  @spec insufficient_stock() :: {:error, :insufficient_stock}
  def insufficient_stock, do: {:error, :insufficient_stock}

  @doc """
  Error cuando se intenta crear un producto que ya existe.
  """
  @spec product_exists() :: {:error, :product_exists}
  def product_exists, do: {:error, :product_exists}

  # ============================================================================
  # Errores de Caché
  # ============================================================================

  @doc """
  Error cuando el producto no se encuentra en la caché de Redis.
  """
  @spec product_not_found_in_cache() :: {:error, :product_not_found_in_cache}
  def product_not_found_in_cache, do: {:error, :product_not_found_in_cache}

  @doc """
  Error cuando el campo de stock no existe en la caché.
  """
  @spec stock_field_not_found() :: {:error, :stock_field_not_found}
  def stock_field_not_found, do: {:error, :stock_field_not_found}

  # ============================================================================
  # Errores de Orden
  # ============================================================================

  @doc """
  Error cuando la orden no se encuentra.
  """
  @spec order_not_found() :: {:error, :order_not_found}
  def order_not_found, do: {:error, :order_not_found}

  @doc """
  Error cuando la orden ya fue procesada.
  """
  @spec order_already_processed() :: {:error, :order_already_processed}
  def order_already_processed, do: {:error, :order_already_processed}

  @doc """
  Error cuando el estado de la orden es inválido para la operación.
  """
  @spec invalid_order_status() :: {:error, :invalid_order_status}
  def invalid_order_status, do: {:error, :invalid_order_status}

  # ============================================================================
  # Errores de Usuario
  # ============================================================================

  @doc """
  Error cuando el usuario no se encuentra.
  """
  @spec user_not_found() :: {:error, :user_not_found}
  def user_not_found, do: {:error, :user_not_found}

  @doc """
  Error cuando el usuario está inactivo.
  """
  @spec user_inactive() :: {:error, :user_inactive}
  def user_inactive, do: {:error, :user_inactive}

  @doc """
  Error cuando el usuario está baneado.
  """
  @spec user_banned() :: {:error, :user_banned}
  def user_banned, do: {:error, :user_banned}

  @doc """
  Error cuando las credenciales son inválidas.
  """
  @spec invalid_credentials() :: {:error, :invalid_credentials}
  def invalid_credentials, do: {:error, :invalid_credentials}

  # ============================================================================
  # Funciones de utilidad
  # ============================================================================

  @doc """
  Convierte un error de dominio a un mensaje legible.

  ## Parámetros

  - `error` - Átomo que representa el error

  ## Ejemplo

      iex> FlashSales.Domain.Errors.to_message(:product_not_found)
      "Producto no encontrado"
  """
  @spec to_message(t()) :: String.t()
  def to_message(:product_not_found), do: "Producto no encontrado"
  def to_message(:product_not_exists), do: "El producto no existe"
  def to_message(:insufficient_stock), do: "Stock insuficiente"
  def to_message(:product_exists), do: "El producto ya existe"
  def to_message(:product_not_found_in_cache), do: "Producto no encontrado en caché"
  def to_message(:stock_field_not_found), do: "Campo de stock no encontrado"
  def to_message(:order_not_found), do: "Orden no encontrada"
  def to_message(:order_already_processed), do: "La orden ya fue procesada"
  def to_message(:invalid_order_status), do: "Estado de orden inválido"
  def to_message(:user_not_found), do: "Usuario no encontrado"
  def to_message(:user_inactive), do: "Usuario inactivo"
  def to_message(:user_banned), do: "Usuario bloqueado"
  def to_message(:invalid_credentials), do: "Credenciales inválidas"
  def to_message(error), do: "Error desconocido: #{inspect(error)}"

  @doc """
  Verifica si un error es retryable (se puede reintentar).

  Los errores de caché generalmente son retryables, mientras que
  los errores de negocio no lo son.

  ## Ejemplo

      iex> FlashSales.Domain.Errors.retryable?(:product_not_found_in_cache)
      true

      iex> FlashSales.Domain.Errors.retryable?(:insufficient_stock)
      false
  """
  @spec retryable?(t()) :: boolean()
  def retryable?(:product_not_found_in_cache), do: true
  def retryable?(:stock_field_not_found), do: true
  def retryable?(_error), do: false
end
