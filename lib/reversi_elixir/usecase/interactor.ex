defmodule ReversiElixir.UseCase.Interactor do
  @moduledoc "Coordinates game operations and returns their output."
  alias ReversiElixir.Domain.Game

  @doc "Starts a new game with the setting."
  def set_setting(game, setting, output), do: start(game, setting, output)

  @doc "Continues the game, or starts a new one when the board or the mode differs."
  def resume(game, setting, output) do
    case Game.continue_with(game, setting) do
      {:ok, game} -> result(game, output)
      :error -> start(game, setting, output)
    end
  end

  @doc "Starts the game again with the same setting."
  def reset(game, output), do: game |> Game.reset() |> result(output)

  @doc "Returns the events that draw the whole board."
  def redraw(game, output), do: game |> Game.redraw() |> result(output)

  @doc "Places a stone; the CPU answers when it is its turn."
  def play(game, y, x, output), do: game |> Game.play(y, x) |> result(output)

  @doc "Takes back the last move."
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
