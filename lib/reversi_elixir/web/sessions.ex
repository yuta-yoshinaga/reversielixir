defmodule ReversiElixir.Web.Sessions do
  @moduledoc "Stores active game processes for browser sessions."
  use GenServer
  alias ReversiElixir.Domain.Game
  alias ReversiElixir.Web.GameServer

  @doc "Starts the session registry with optional name, clock, TTL, limit, and cleanup interval."
  def start_link(opts \\ []), do: GenServer.start(__MODULE__, opts, Keyword.take(opts, [:name]))

  @doc "Finds and touches a live session."
  def find(pid, id), do: GenServer.call(pid, {:find, id})

  @doc "Creates a session for a game."
  def create(pid, game), do: GenServer.call(pid, {:create, game})

  @doc "Touches a session without scanning other entries."
  def touch(pid, id), do: GenServer.call(pid, {:touch, id})

  @doc "Returns the number of stored sessions."
  def size(pid), do: GenServer.call(pid, :size)

  @impl true
  @doc "Initializes the registry and its cleanup timer."
  def init(opts) do
    interval = Keyword.get(opts, :cleanup_interval, 60_000)
    Process.send_after(self(), :cleanup, interval)

    {:ok,
     %{
       entries: %{},
       clock: Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end),
       ttl: Keyword.get(opts, :ttl, 86_400_000),
       limit: Keyword.get(opts, :limit, 10_000),
       interval: interval
     }}
  end

  @impl true
  @doc "Handles session registry requests."
  def handle_call({:find, id}, _from, state) do
    now = state.clock.()

    case Map.get(state.entries, id) do
      %{pid: pid, at: at} when now - at < state.ttl ->
        entries = Map.update!(state.entries, id, &%{&1 | at: now})
        {:reply, {:ok, pid}, %{state | entries: entries}}

      _ ->
        {entries, _} = remove(state.entries, id)
        {:reply, :error, %{state | entries: entries}}
    end
  end

  def handle_call({:create, %Game{} = game}, _from, state) do
    now = state.clock.()
    entries = expire(state.entries, now, state.ttl)
    entries = if map_size(entries) >= state.limit, do: evict_oldest(entries), else: entries
    id = :crypto.strong_rand_bytes(32) |> Base.encode16(case: :lower)
    {:ok, pid} = GameServer.start_link({self(), game.picker, game})
    Process.unlink(pid)
    ref = Process.monitor(pid)
    entries = Map.put(entries, id, %{pid: pid, at: now, ref: ref})
    {:reply, {id, pid}, %{state | entries: entries}}
  end

  def handle_call({:touch, id}, _from, state) do
    now = state.clock.()

    entries =
      case Map.get(state.entries, id) do
        %{at: at} when now - at < state.ttl -> Map.update!(state.entries, id, &%{&1 | at: now})
        _ -> state.entries
      end

    {:reply, :ok, %{state | entries: entries}}
  end

  def handle_call(:size, _from, state), do: {:reply, map_size(state.entries), state}

  @impl true
  @doc "Handles cleanup timers and monitored process exits."
  def handle_info(:cleanup, state) do
    state = %{state | entries: expire(state.entries, state.clock.(), state.ttl)}
    Process.send_after(self(), :cleanup, state.interval)
    {:noreply, state}
  end

  def handle_info({:DOWN, ref, :process, _pid, _reason}, state) do
    entries = Enum.reject(state.entries, fn {_id, entry} -> entry.ref == ref end) |> Map.new()
    {:noreply, %{state | entries: entries}}
  end

  defp expire(entries, now, ttl) do
    expired = for {id, entry} <- entries, now - entry.at >= ttl, do: id
    Enum.reduce(expired, entries, fn id, current -> elem(remove(current, id), 0) end)
  end

  defp evict_oldest(entries) do
    {id, _} = Enum.min_by(entries, fn {_id, entry} -> entry.at end)
    elem(remove(entries, id), 0)
  end

  defp remove(entries, id) do
    case Map.pop(entries, id) do
      {nil, entries} ->
        {entries, nil}

      {entry, entries} ->
        Process.demonitor(entry.ref, [:flush])
        if Process.alive?(entry.pid), do: Process.exit(entry.pid, :shutdown)
        {entries, entry.pid}
    end
  end
end
