defmodule FlashSales.Domain.User do
  @moduledoc """
  Domain entity representing a user in the flash sales system.

  Users can have different roles and statuses in the system.

  ## Available Roles

  - `:admin` - Administrator with full access
  - `:customer` - Regular customer who can make purchases

  ## User Statuses

  - `:active` - Active user who can operate in the system
  - `:inactive` - Deactivated user
  - `:banned` - Blocked user

  ## Example

      iex> user = %FlashSales.Domain.User{
      ...>   id: 1,
      ...>   name: "Juan Pérez",
      ...>   email: "juan@example.com",
      ...>   rol: :customer,
      ...>   status: :active
      ...> }
  """

  @typedoc """
  Possible user roles.
  """
  @type rol :: :admin | :customer

  @typedoc """
  Possible user statuses.
  """
  @type status :: :active | :inactive | :banned

  @typedoc """
  Structure representing a user.

  ## Fields

  - `id` - Unique numeric identifier of the user
  - `name` - Full name of the user
  - `email` - Email address (unique in the system)
  - `password` - Hashed user password
  - `rol` - User role in the system
  - `status` - Current user status
  - `created_at` - Creation date and time
  - `updated_at` - Last update date and time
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
  Creates a new user with the provided values.

  By default, the user is created with `:customer` role and `:active` status.

  ## Parameters

  - `attrs` - Map with the user attributes

  ## Example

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
  Checks if the user is active.

  ## Example

      iex> user = %FlashSales.Domain.User{status: :active}
      iex> FlashSales.Domain.User.active?(user)
      true
  """
  @spec active?(t()) :: boolean()
  def active?(%__MODULE__{status: :active}), do: true
  def active?(_user), do: false

  @doc """
  Checks if the user is an administrator.

  ## Example

      iex> user = %FlashSales.Domain.User{rol: :admin}
      iex> FlashSales.Domain.User.admin?(user)
      true
  """
  @spec admin?(t()) :: boolean()
  def admin?(%__MODULE__{rol: :admin}), do: true
  def admin?(_user), do: false

  @doc """
  Checks if the user can make purchases.

  A user can purchase if they are active and not banned.

  ## Example

      iex> user = %FlashSales.Domain.User{status: :active, rol: :customer}
      iex> FlashSales.Domain.User.can_purchase?(user)
      true
  """
  @spec can_purchase?(t()) :: boolean()
  def can_purchase?(%__MODULE__{status: :active}), do: true
  def can_purchase?(_user), do: false
end
