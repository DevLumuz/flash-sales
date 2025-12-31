defmodule FlashSales.Domain.User do
  @moduledoc """
  Entidad de dominio que representa un usuario en el sistema de ventas flash.

  Los usuarios pueden tener diferentes roles y estados en el sistema.

  ## Roles disponibles

  - `:admin` - Administrador con acceso completo
  - `:customer` - Cliente regular que puede realizar compras

  ## Estados del usuario

  - `:active` - Usuario activo que puede operar en el sistema
  - `:inactive` - Usuario desactivado
  - `:banned` - Usuario bloqueado

  ## Ejemplo

      iex> user = %FlashSales.Domain.User{
      ...>   id: 1,
      ...>   name: "Juan Pérez",
      ...>   email: "juan@example.com",
      ...>   rol: :customer,
      ...>   status: :active
      ...> }
  """

  @typedoc """
  Roles posibles de un usuario.
  """
  @type rol :: :admin | :customer

  @typedoc """
  Estados posibles de un usuario.
  """
  @type status :: :active | :inactive | :banned

  @typedoc """
  Estructura que representa un usuario.

  ## Campos

  - `id` - Identificador único numérico del usuario
  - `name` - Nombre completo del usuario
  - `email` - Correo electrónico (único en el sistema)
  - `password` - Contraseña hasheada del usuario
  - `rol` - Rol del usuario en el sistema
  - `status` - Estado actual del usuario
  - `created_at` - Fecha y hora de creación
  - `updated_at` - Fecha y hora de última actualización
  """
  @type t :: %__MODULE__{
          id: integer() | nil,
          name: String.t(),
          email: String.t(),
          password: String.t() | nil,
          rol: rol(),
          status: status(),
          created_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  @derive {Jason.Encoder, only: [:id, :name, :email, :rol, :status, :created_at, :updated_at]}
  defstruct [
    :id,
    :name,
    :email,
    :password,
    :rol,
    :status,
    :created_at,
    :updated_at
  ]

  @doc """
  Crea un nuevo usuario con los valores proporcionados.

  Por defecto, el usuario se crea con rol `:customer` y estado `:active`.

  ## Parámetros

  - `attrs` - Mapa con los atributos del usuario

  ## Ejemplo

      iex> FlashSales.Domain.User.new(%{
      ...>   name: "María García",
      ...>   email: "maria@example.com",
      ...>   password: "hashed_password"
      ...> })
      %FlashSales.Domain.User{
        id: nil,
        name: "María García",
        email: "maria@example.com",
        password: "hashed_password",
        rol: :customer,
        status: :active,
        created_at: nil,
        updated_at: nil
      }
  """
  @spec new(map()) :: t()
  def new(attrs) when is_map(attrs) do
    %__MODULE__{
      id: Map.get(attrs, :id),
      name: Map.get(attrs, :name),
      email: Map.get(attrs, :email),
      password: Map.get(attrs, :password),
      rol: Map.get(attrs, :rol, :customer),
      status: Map.get(attrs, :status, :active),
      created_at: Map.get(attrs, :created_at),
      updated_at: Map.get(attrs, :updated_at)
    }
  end

  @doc """
  Verifica si el usuario está activo.

  ## Ejemplo

      iex> user = %FlashSales.Domain.User{status: :active}
      iex> FlashSales.Domain.User.active?(user)
      true
  """
  @spec active?(t()) :: boolean()
  def active?(%__MODULE__{status: :active}), do: true
  def active?(_user), do: false

  @doc """
  Verifica si el usuario es administrador.

  ## Ejemplo

      iex> user = %FlashSales.Domain.User{rol: :admin}
      iex> FlashSales.Domain.User.admin?(user)
      true
  """
  @spec admin?(t()) :: boolean()
  def admin?(%__MODULE__{rol: :admin}), do: true
  def admin?(_user), do: false

  @doc """
  Verifica si el usuario puede realizar compras.

  Un usuario puede comprar si está activo y no está baneado.

  ## Ejemplo

      iex> user = %FlashSales.Domain.User{status: :active, rol: :customer}
      iex> FlashSales.Domain.User.can_purchase?(user)
      true
  """
  @spec can_purchase?(t()) :: boolean()
  def can_purchase?(%__MODULE__{status: :active}), do: true
  def can_purchase?(_user), do: false
end
