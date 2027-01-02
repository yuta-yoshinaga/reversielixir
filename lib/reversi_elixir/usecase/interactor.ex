defmodule ReversiElixir.UseCase.Interactor do
  @moduledoc "Coordinates game operations and returns their output."
  alias ReversiElixir.Domain.Game

  def set_setting(game, setting, output), do: start(game, setting, output)

  def resume(game, setting, output) do
    case Game.continue_with(game, setting) do
      {:ok, game} -> result(game, output)
      :error -> start(game, setting, output)
    end
  end

  def reset(game, output), do: game |> Game.reset() |> result(output)
  def redraw(game, output), do: game |> Game.redraw() |> result(output)
  def play(game, y, x, output), do: game |> Game.play(y, x) |> result(output)
  def undo(game, output), do: game |> Game.undo() |> result(output)

  defp start(game, setting, output) do
    case Game.start(game, setting) do
      {:ok, game} -> result(game, output)
      _ -> {:error, :invalid_setting}
    end
  end

  defp result(game, output) do
    {events, game} = Game.take_events(game)
    {:ok, output.(events), game}
  end
end
