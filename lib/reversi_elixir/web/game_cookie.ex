defmodule ReversiElixir.Web.GameCookie do
  @moduledoc false
  alias ReversiElixir.Domain.{Game, Setting}

  def encode(%Game{} = game) do
    moves =
      Enum.map_join(game.moves, fn {_color, {y, x}} ->
        <<Integer.to_string(y, 36)::binary, Integer.to_string(x, 36)::binary>>
      end)

    s = game.setting

    "2.#{s.mode}.#{s.level}.#{if(s.player == :black, do: 1, else: 2)}.#{s.assist}.#{s.speed}.#{if(s.end_anim, do: 1, else: 0)}.#{s.size}.#{if(game.undone, do: 1, else: 0)}.#{moves}"
  end

  def decode(value, picker) when is_binary(value) and byte_size(value) <= 864 do
    with true <- String.valid?(value),
         ["2", mode, level, player, assist, speed, anim, size, undone, moves] <-
           String.split(value, "."),
         {mode, ""} <- Integer.parse(mode),
         {level, ""} <- Integer.parse(level),
         {player, ""} <- Integer.parse(player),
         {assist, ""} <- Integer.parse(assist),
         {speed, ""} <- Integer.parse(speed),
         {anim, ""} <- Integer.parse(anim),
         {size, ""} <- Integer.parse(size),
         {undone, ""} <- Integer.parse(undone),
         true <- mode in 0..1 and level in 0..3 and player in [1, 2],
         true <- assist in 0..1 and speed in 0..2 and anim in [0, 1] and undone in [0, 1],
         true <- rem(byte_size(moves), 2) == 0 and String.match?(moves, ~r/\A[a-z0-9]*\z/),
         {:ok, points} <- parse_moves(moves),
         setting <- %Setting{
           mode: mode,
           level: level,
           player: if(player == 1, do: :black, else: :white),
           assist: assist,
           speed: speed,
           end_anim: anim == 1,
           size: size
         },
         {:ok, game} <- Game.replay(setting, points, undone == 1, picker) do
      {:ok, game}
    else
      _ -> :error
    end
  rescue
    _ -> :error
  end

  def decode(_, _), do: :error

  defp parse_moves(moves) do
    moves
    |> String.graphemes()
    |> Enum.chunk_every(2)
    |> Enum.reduce_while({:ok, []}, fn [y, x], {:ok, acc} ->
      case {Integer.parse(y, 36), Integer.parse(x, 36)} do
        {{yy, ""}, {xx, ""}} -> {:cont, {:ok, acc ++ [{yy, xx}]}}
        _ -> {:halt, :error}
      end
    end)
  end
end
