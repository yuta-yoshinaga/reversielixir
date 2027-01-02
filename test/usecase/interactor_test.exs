defmodule ReversiElixir.UseCase.InteractorTest do
  use ExUnit.Case, async: true
  alias ReversiElixir.Domain.{Game, Setting}
  alias ReversiElixir.UseCase.Interactor

  defp game, do: Game.new(fn _ -> 0 end)
  defp output(events), do: events

  test "sets a setting and returns drained events" do
    assert {:ok, events, next} = Interactor.set_setting(game(), %Setting{size: 6}, &output/1)
    assert is_list(events)
    assert next.setting.size == 6
    assert next.events == []
  end

  test "rejects an invalid setting when starting" do
    assert {:error, :invalid_setting} =
             Interactor.set_setting(game(), %Setting{size: 5}, &output/1)
  end

  test "resumes a compatible game" do
    current = game()
    setting = %{current.setting | speed: 2}
    assert {:ok, events, next} = Interactor.resume(current, setting, &output/1)
    assert is_list(events)
    assert next.setting.speed == 2
    assert next.events == []
  end

  test "starts a new game when resume is incompatible" do
    current = game()
    assert {:ok, events, next} = Interactor.resume(current, %Setting{size: 6}, &output/1)
    assert is_list(events)
    assert next.setting.size == 6
    assert next.events == []
  end

  test "rejects an invalid setting when resume falls back to start" do
    assert {:error, :invalid_setting} = Interactor.resume(game(), %Setting{size: 5}, &output/1)
  end

  test "resets the game and returns drained events" do
    assert {:ok, events, next} = Interactor.reset(game(), &output/1)
    assert is_list(events)
    assert next.events == []
  end

  test "redraws the game and returns drained events" do
    assert {:ok, events, next} = Interactor.redraw(game(), &output/1)
    assert is_list(events)
    assert next.events == []
  end

  test "plays a move and returns drained events" do
    assert {:ok, events, next} = Interactor.play(game(), 2, 3, &output/1)
    assert is_list(events)
    assert next.events == []
  end

  test "undoes and returns drained events" do
    assert {:ok, events, next} = Interactor.undo(game(), &output/1)
    assert is_list(events)
    assert next.events == []
  end
end
