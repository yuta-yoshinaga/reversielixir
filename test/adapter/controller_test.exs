defmodule ReversiElixir.Adapter.ControllerTest do
  use ExUnit.Case, async: true

  test "rejects invalid settings without changing game" do
    g = ReversiElixir.Domain.Game.new(&(:rand.uniform(&1) - 1))

    assert {:bad_request, _, ^g} =
             ReversiElixir.Adapter.Controller.execute(
               %{"func" => "setSetting", "para" => ~s({"MasuCnt":21})},
               g,
               false
             )
  end
end
