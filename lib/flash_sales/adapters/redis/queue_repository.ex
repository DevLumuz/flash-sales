defmodule FlashSales.Adapters.Redis.QueueRepository do
  @moduledoc """
  Implementación del repositorio de cola usando Redis.

  Este módulo implementa el behaviour `FlashSales.Ports.QueueRepository`
  utilizando Redix como cliente de Redis. Proporciona una cola FIFO
  con acknowledgment para el procesamiento asíncrono de órdenes.

  ## Arquitectura de la cola

  La cola utiliza dos listas en Redis:

  - `queue:pending` - Órdenes esperando ser procesadas (LPUSH)
  - `queue:processing` - Órdenes siendo procesadas actualmente (BRPOPLPUSH)

  ## Flujo de procesamiento

  ```
  ┌─────────────┐    LPUSH     ┌─────────────┐
  │   Cliente   │ ──────────▶  │   pending   │
  └─────────────┘              └─────────────┘
                                     │
                               BRPOPLPUSH (2s timeout)
                                     │
                                     ▼
                               ┌─────────────┐
                               │ processing  │
                               └─────────────┘
                                     │
                    ┌────────────────┼────────────────┐
                    │                │                │
                 Éxito            Fallo           Timeout
                    │                │                │
                 LREM             Retry         recover_stuck_jobs
                    │                │                │
                    ▼                ▼                ▼
               Completado      Re-encolar      Mover a pending
  ```

  ## Configuración

  El proceso Redix debe estar registrado con el nombre `:redix`.

  ## Ejemplo de uso

      iex> queue_order = QueueOrder.new(%{order_id: "uuid", product_id: "uuid", ...})
      iex> QueueRepository.send(queue_order)
      :ok

      iex> {:ok, queue_order, raw} = QueueRepository.get()
      iex> # ... procesar orden ...
      iex> QueueRepository.ack(raw)
      :ok
  """

  @behaviour FlashSales.Ports.QueueRepository

  alias FlashSales.Domain.QueueOrder

  # Nombres de las colas en Redis
  @pending_queue "queue:pending"
  @processing_queue "queue:processing"

  # Timeout para BRPOPLPUSH en segundos (más largo para Redis Cloud)
  @pop_timeout 5

  @doc """
  Encola una orden para procesamiento asíncrono.

  La orden se serializa a JSON y se agrega al inicio de la cola
  `queue:pending` usando LPUSH. Esto implementa un patrón FIFO
  cuando se combina con BRPOPLPUSH.

  ## Parámetros

  - `queue_order` - Estructura `%QueueOrder{}` con los datos del job

  ## Retorno

  - `:ok` - La orden fue encolada exitosamente
  - `{:error, :serialization_failed}` - Error al serializar a JSON
  - `{:error, reason}` - Error de Redis al encolar

  ## Ejemplo

      iex> queue_order = %QueueOrder{
      ...>   order_id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   product_id: "660e8400-e29b-41d4-a716-446655440001",
      ...>   user_id: "770e8400-e29b-41d4-a716-446655440002",
      ...>   quantity: 2,
      ...>   created_at: DateTime.utc_now()
      ...> }
      iex> QueueRepository.send(queue_order)
      :ok
  """
  @impl true
  @spec send(QueueOrder.t()) :: :ok | {:error, term()}
  def send(%QueueOrder{} = queue_order) do
    case QueueOrder.to_json(queue_order) do
      {:ok, json} ->
        case Redix.command(:redix, ["LPUSH", @pending_queue, json]) do
          {:ok, _length} ->
            :ok

          {:error, reason} ->
            {:error, reason}
        end

      {:error, _reason} ->
        {:error, :serialization_failed}
    end
  end

  @doc """
  Obtiene la siguiente orden de la cola para procesar.

  Utiliza BRPOPLPUSH para mover atómicamente la orden de
  `queue:pending` a `queue:processing`. Esta operación es
  bloqueante con un timeout de #{@pop_timeout} segundos.

  ## Retorno

  - `{:ok, queue_order, raw}` - Orden obtenida exitosamente
    - `queue_order` - Estructura `%QueueOrder{}` deserializada
    - `raw` - String JSON original (necesario para `ack/1`)
  - `{:error, :timeout}` - No hay órdenes disponibles (timeout alcanzado)
  - `{:error, :deserialization_failed}` - Error al deserializar JSON
  - `{:error, reason}` - Error de Redis

  ## Ejemplo

      iex> QueueRepository.get()
      {:ok, %QueueOrder{order_id: "...", ...}, "{\"order_id\":\"...\"}"}

  ## Notas de implementación

  - BRPOPLPUSH garantiza que la orden no se pierda si el worker falla
  - El valor `raw` debe preservarse exactamente para hacer `ack/1`
  - Si el timeout expira, retorna `{:error, :timeout}`
  """
  @impl true
  @spec get(atom()) :: {:ok, QueueOrder.t(), String.t()} | {:error, term()}
  def get(redis_conn \\ :redix) do
    # Timeout del comando debe ser mayor que el timeout de BRPOPLPUSH (5s) + margen
    case Redix.command(redis_conn, ["BRPOPLPUSH", @pending_queue, @processing_queue, @pop_timeout], timeout: 10_000) do
      {:ok, nil} ->
        {:error, :timeout}

      {:ok, raw} when is_binary(raw) ->
        case QueueOrder.from_json(raw) do
          {:ok, queue_order} ->
            {:ok, queue_order, raw}

          {:error, _reason} ->
            {:error, :deserialization_failed}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Confirma el procesamiento exitoso de una orden.

  Remueve la orden de la lista `queue:processing` usando LREM
  después de que el worker la haya procesado correctamente.

  ## Parámetros

  - `raw` - String JSON original de la orden (obtenido de `get/0`)

  ## Retorno

  - `:ok` - La orden fue removida exitosamente
  - `{:error, reason}` - Error de Redis al confirmar

  ## Ejemplo

      iex> {:ok, queue_order, raw} = QueueRepository.get()
      iex> # ... procesar orden exitosamente ...
      iex> QueueRepository.ack(raw)
      :ok

  ## Notas de implementación

  - LREM count=1 remueve la primera ocurrencia del valor
  - Si el valor no existe, LREM retorna 0 (no es un error)
  """
  @impl true
  @spec ack(String.t()) :: :ok | {:error, term()}
  def ack(raw) when is_binary(raw) do
    case Redix.command(:redix, ["LREM", @processing_queue, 1, raw]) do
      {:ok, _removed_count} ->
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Recupera órdenes atascadas en procesamiento.

  Busca órdenes en la lista `queue:processing` que llevan más tiempo
  del especificado y las devuelve a la cola `queue:pending` para
  ser reprocesadas.

  ## Parámetros

  - `timeout_ms` - Tiempo máximo en milisegundos que una orden puede
    estar en `processing` antes de considerarse atascada

  ## Retorno

  - `:ok` - Recuperación completada (puede no haber movido ninguna orden)
  - `{:error, reason}` - Error durante la recuperación

  ## Ejemplo

      iex> # Recuperar órdenes atascadas por más de 5 minutos (300,000 ms)
      iex> QueueRepository.recover_stuck_jobs(300_000)
      :ok

  ## Algoritmo

  1. Obtiene todas las órdenes en `queue:processing` con LRANGE
  2. Para cada orden, verifica si `created_at` + timeout < ahora
  3. Si está atascada:
     - Remueve de `queue:processing` con LREM
     - Re-encola en `queue:pending` con LPUSH

  ## Casos de uso

  - Worker que crashea sin hacer `ack/1`
  - Timeout de procesamiento excedido
  - Reinicio del sistema

  ## Notas de implementación

  Esta función debe ejecutarse periódicamente (ej: cada minuto)
  por un proceso supervisor o un GenServer con `:timer.send_interval/2`.
  """
  @impl true
  @spec recover_stuck_jobs(pos_integer()) :: :ok | {:error, term()}
  def recover_stuck_jobs(timeout_ms) when is_integer(timeout_ms) and timeout_ms > 0 do
    case Redix.command(:redix, ["LRANGE", @processing_queue, 0, -1]) do
      {:ok, jobs} when is_list(jobs) ->
        now = DateTime.utc_now()
        timeout_seconds = div(timeout_ms, 1000)

        Enum.each(jobs, fn raw ->
          recover_if_stuck(raw, now, timeout_seconds)
        end)

        :ok

      {:ok, _} ->
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  # ============================================================================
  # Funciones privadas auxiliares
  # ============================================================================

  # Verifica si un job está atascado y lo recupera si es necesario
  @spec recover_if_stuck(String.t(), DateTime.t(), integer()) :: :ok
  defp recover_if_stuck(raw, now, timeout_seconds) do
    case QueueOrder.from_json(raw) do
      {:ok, queue_order} ->
        if is_stuck?(queue_order, now, timeout_seconds) do
          move_to_pending(raw)
        end

        :ok

      {:error, _reason} ->
        # Si no podemos deserializar, lo movemos a pending de todos modos
        # para que sea reprocesado o falle de forma controlada
        move_to_pending(raw)
        :ok
    end
  end

  # Verifica si un job ha excedido el timeout
  @spec is_stuck?(QueueOrder.t(), DateTime.t(), integer()) :: boolean()
  defp is_stuck?(%QueueOrder{created_at: nil}, _now, _timeout_seconds), do: true

  defp is_stuck?(%QueueOrder{created_at: created_at}, now, timeout_seconds) do
    diff = DateTime.diff(now, created_at, :second)
    diff > timeout_seconds
  end

  # Mueve un job de processing a pending
  @spec move_to_pending(String.t()) :: :ok | {:error, term()}
  defp move_to_pending(raw) do
    # Primero removemos de processing
    case Redix.command(:redix, ["LREM", @processing_queue, 1, raw]) do
      {:ok, removed} when removed > 0 ->
        # Solo re-encolamos si efectivamente lo removimos
        case Redix.command(:redix, ["LPUSH", @pending_queue, raw]) do
          {:ok, _length} -> :ok
          {:error, reason} -> {:error, reason}
        end

      {:ok, 0} ->
        # El job ya no estaba en processing (posiblemente ya fue procesado)
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end
