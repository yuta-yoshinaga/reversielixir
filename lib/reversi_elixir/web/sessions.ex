defmodule ReversiElixir.Web.Sessions do
  @moduledoc false
  use GenServer
  alias ReversiElixir.Domain.Game
  alias ReversiElixir.Web.GameServer
  @ttl 86_400_000
  @limit 10_000

  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts)
  def find(pid, id), do: GenServer.call(pid, {:find, id})
  def create(pid, game), do: GenServer.call(pid, {:create, game})
  def touch(pid, id), do: GenServer.call(pid, {:touch, id})
  def size(pid), do: GenServer.call(pid, :size)

  def init(opts) do
    interval = Keyword.get(opts, :cleanup_interval, 60_000)
    Process.send_after(self(), :cleanup, interval)

    {:ok,
     %{
       entries: %{},
       clock: Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end),
       interval: interval
     }}
  end

  def handle_call({:find, id}, _from, state) do
    now = state.clock.()

    case Map.get(state.entries, id) do
      %{pid: pid, at: at} when now - at < @ttl ->
        entries = put_in(state.entries[id].at, now)
        {:reply, {:ok, pid}, %{state | entries: entries}}

      _ ->
        {entries, _} = remove(state.entries, id)
        {:reply, :error, %{state | entries: entries}}
    end
  end

  def handle_call({:create, %Game{} = game}, _from, state) do
    now = state.clock.()
    state = expire(state, now)

    {entries, _} =
      if map_size(state.entries) >= @limit,
        do: evict_oldest(state.entries),
        else: {state.entries, nil}

    id = :crypto.strong_rand_bytes(32) |> Base.encode16(case: :lower)
    {:ok, pid} = GameServer.start_link({self(), game.picker, game})
    Process.unlink(pid)
    ref = Process.monitor(pid)
    entries = Map.put(entries, id, %{pid: pid, at: now, ref: ref})
    {:reply, {id, pid}, %{state | entries: entries}}
  end

  def handle_call({:touch, id}, _from, state) do
    now = state.clock.()
    state = expire(state, now)

    {:reply, :ok,
     update_in(state.entries[id], fn entry -> if entry, do: %{entry | at: now}, else: nil end)
     |> then(&%{state | entries: &1})}
  end

  def handle_call(:size, _from, state), do: {:reply, map_size(state.entries), state}

  def handle_info(:cleanup, state) do
    state = expire(state, state.clock.())
    Process.send_after(self(), :cleanup, state.interval)
    {:noreply, state}
  end

  def handle_info({:DOWN, ref, :process, _pid, _reason}, state) do
    entries = Enum.reject(state.entries, fn {_id, e} -> e.ref == ref end) |> Map.new()
    {:noreply, %{state | entries: entries}}
  end

  defp expire(state, now) do
    entries =
      Enum.reduce(state.entries, state.entries, fn {id, e}, acc ->
        if now - e.at >= @ttl, do: elem(remove(acc, id), 0), else: acc
      end)

    %{state | entries: entries}
  end

  defp evict_oldest(entries) do
    {id, _} = Enum.min_by(entries, fn {_id, e} -> e.at end)
    remove(entries, id)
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
