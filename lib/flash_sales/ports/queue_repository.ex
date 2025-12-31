defmodule FlashSales.Ports.QueueRepository do
  @moduledoc """
  Behaviour que define el contrato para el repositorio de cola.

  Este módulo establece las operaciones necesarias para gestionar
  la cola de procesamiento de órdenes. Implementa un patrón FIFO
  con acknowledgment para garantizar que ninguna orden se pierda.

  ## Arquitectura de la cola

  La cola utiliza dos listas en Redis:

  - `pending` - Órdenes esperando ser procesadas
  - `processing` - Órdenes siendo procesadas actualmente

  ## Flujo de procesamiento

  1. `send/1` - Agrega orden a la cola `pending`
  2. `get/0` - Mueve orden de `pending` a `processing` (BRPOPLPUSH)
  3. `ack/1` - Remueve orden de `processing` tras éxito
  4. En caso de fallo, la orden permanece en `processing`
  5. `recover_stuck_jobs/1` - Devuelve órdenes antiguas a `pending`

  ## Funciones requeridas

  - `send/1` - Encola una orden para procesamiento
  - `get/0` - Obtiene la siguiente orden a procesar
  - `ack/1` - Confirma procesamiento exitoso
  - `recover_stuck_jobs/1` - Recupera órdenes atascadas

  ## Ejemplo de implementación

      defmodule FlashSales.Adapters.RedisQueueRepository do
        @behaviour FlashSales.Ports.QueueRepository

        @impl true
        def send(queue_order), do: # implementación con LPUSH
      end
  """

  alias FlashSales.Domain.QueueOrder

  @doc """
  Encola una orden para procesamiento asíncrono.

  La orden se agrega al final de la cola `pending` siguiendo
  el patrón FIFO (First In, First Out).

  ## Parámetros

  - `queue_order` - Estructura `%QueueOrder{}` con los datos del job

  ## Retorno

  - `:ok` - La orden fue encolada exitosamente
  - `{:error, reason}` - Error al encolar la orden

  ## Ejemplo

      iex> queue_order = %QueueOrder{
      ...>   order_id: order_uuid,
      ...>   product_id: product_uuid,
      ...>   user_id: user_uuid,
      ...>   quantity: 2,
      ...>   created_at: DateTime.utc_now()
      ...> }
      iex> QueueRepository.send(queue_order)
      :ok
  """
  @callback send(queue_order :: QueueOrder.t()) :: :ok | {:error, term()}

  @doc """
  Obtiene la siguiente orden de la cola para procesar.

  Utiliza BRPOPLPUSH (o BLMOVE en Redis 6.2+) para mover atómicamente
  la orden de `pending` a `processing`. Esta operación es bloqueante
  y esperará hasta que haya una orden disponible.

  ## Retorno

  - `{:ok, queue_order, raw}` - Orden obtenida exitosamente
    - `queue_order` - Estructura `%QueueOrder{}` deserializada
    - `raw` - String JSON original (necesario para `ack/1`)
  - `{:error, :timeout}` - No hay órdenes disponibles (timeout)
  - `{:error, reason}` - Error al obtener la orden

  ## Ejemplo

      iex> QueueRepository.get()
      {:ok, %QueueOrder{order_id: "...", ...}, "{\"order_id\":\"...\"}"}

  ## Notas de implementación

  El valor `raw` debe preservarse exactamente como se recibió de Redis
  para poder hacer `ack/1` correctamente usando LREM.
  """
  @callback get(redis_conn :: atom()) :: {:ok, QueueOrder.t(), raw :: String.t()} | {:error, term()}

  @doc """
  Confirma el procesamiento exitoso de una orden.

  Remueve la orden de la lista `processing` después de que
  el worker la haya procesado correctamente.

  ## Parámetros

  - `raw` - String JSON original de la orden (obtenido de `get/0`)

  ## Retorno

  - `:ok` - La orden fue removida exitosamente
  - `{:error, reason}` - Error al confirmar la orden

  ## Ejemplo

      iex> {:ok, queue_order, raw} = QueueRepository.get()
      iex> # ... procesar orden ...
      iex> QueueRepository.ack(raw)
      :ok

  ## Notas de implementación

  Usa LREM para remover el elemento exacto de la lista `processing`.
  """
  @callback ack(raw :: String.t()) :: :ok | {:error, term()}

  @doc """
  Recupera órdenes atascadas en procesamiento.

  Busca órdenes en la lista `processing` que llevan más tiempo
  del especificado y las devuelve a la cola `pending` para
  ser reprocesadas.

  ## Parámetros

  - `timeout` - Tiempo máximo en milisegundos que una orden puede
    estar en `processing` antes de considerarse atascada

  ## Retorno

  - `:ok` - Recuperación completada (puede no haber movido ninguna orden)
  - `{:error, reason}` - Error durante la recuperación

  ## Ejemplo

      iex> # Recuperar órdenes atascadas por más de 5 minutos
      iex> QueueRepository.recover_stuck_jobs(300_000)
      :ok

  ## Casos de uso

  - Worker que crashea sin hacer `ack/1`
  - Timeout de procesamiento excedido
  - Reinicio del sistema

  ## Notas de implementación

  Esta función debe ejecutarse periódicamente (ej: cada minuto)
  por un proceso supervisor para garantizar que no se pierdan órdenes.
  """
  @callback recover_stuck_jobs(timeout :: pos_integer()) :: :ok | {:error, term()}
end
