defmodule ReversiElixir.Web.SessionsTest do
  use ExUnit.Case, async: true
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
end
