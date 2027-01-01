defmodule ReversiElixir.Web.SessionsTest do
  use ExUnit.Case, async: true
  @moduletag :web
  alias ReversiElixir.Domain.Game
  alias ReversiElixir.Web.Sessions

  test "ids are random hex and unknown ids are never adopted" do
    {:ok, sessions} = Sessions.start_link([])
    {id, pid} = Sessions.create(sessions, Game.new(fn _ -> 0 end))
    assert byte_size(id) == 64
    assert Regex.match?(~r/\A[0-9a-f]{64}\z/, id)
    assert {:ok, ^pid} = Sessions.find(sessions, id)
    assert :error = Sessions.find(sessions, String.duplicate("b", 64))
  end

  test "a named registry starts unlinked and supports deterministic expiry" do
    now = :atomics.new(1, [])
    :atomics.put(now, 1, 100)
    clock = fn -> :atomics.get(now, 1) end
    name = Module.concat(__MODULE__, NamedRegistry)

    {:ok, sessions} =
      Sessions.start_link(name: name, clock: clock, ttl: 20, cleanup_interval: 60_000)

    assert Process.alive?(sessions)
    assert Process.whereis(name) == sessions
    {id, pid} = Sessions.create(sessions, Game.new(fn _ -> 0 end))
    :atomics.put(now, 1, 119)
    assert {:ok, ^pid} = Sessions.find(sessions, id)
    :atomics.put(now, 1, 140)
    assert :error = Sessions.find(sessions, id)
    GenServer.stop(sessions)
  end

  test "touch does not expire other entries during a request" do
    now = :atomics.new(1, [])
    :atomics.put(now, 1, 0)
    clock = fn -> :atomics.get(now, 1) end
    {:ok, sessions} = Sessions.start_link(clock: clock, ttl: 10, cleanup_interval: 60_000)
    {first, _} = Sessions.create(sessions, Game.new(fn _ -> 0 end))
    :atomics.put(now, 1, 5)
    {second, _} = Sessions.create(sessions, Game.new(fn _ -> 0 end))
    :atomics.put(now, 1, 11)
    assert :ok = Sessions.touch(sessions, second)
    assert Sessions.size(sessions) == 2
    assert :error = Sessions.find(sessions, first)
    assert Sessions.size(sessions) == 1
    GenServer.stop(sessions)
  end

  test "creation evicts the oldest live session only after removing expired entries" do
    now = :atomics.new(1, [])
    :atomics.put(now, 1, 0)
    clock = fn -> :atomics.get(now, 1) end

    {:ok, sessions} =
      Sessions.start_link(clock: clock, ttl: 50, limit: 2, cleanup_interval: 60_000)

    {oldest, _} = Sessions.create(sessions, Game.new(fn _ -> 0 end))
    :atomics.put(now, 1, 1)
    {recent, _} = Sessions.create(sessions, Game.new(fn _ -> 0 end))
    :atomics.put(now, 1, 2)
    assert {:ok, _} = Sessions.find(sessions, oldest)
    :atomics.put(now, 1, 3)
    {newest, _} = Sessions.create(sessions, Game.new(fn _ -> 0 end))
    assert :error = Sessions.find(sessions, recent)
    assert {:ok, _} = Sessions.find(sessions, oldest)
    assert {:ok, _} = Sessions.find(sessions, newest)
    :atomics.put(now, 1, 60)
    {after_expiry, _} = Sessions.create(sessions, Game.new(fn _ -> 0 end))
    assert Sessions.size(sessions) == 1
    assert {:ok, _} = Sessions.find(sessions, after_expiry)
    GenServer.stop(sessions)
  end
end
