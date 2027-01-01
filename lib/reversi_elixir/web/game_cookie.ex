defmodule ReversiElixir.Web.GameCookie do
  @moduledoc "Encodes and restores games stored in browser cookies."
  alias ReversiElixir.Domain.{Game, Setting}

  @doc "Encodes a game as a compact cookie value."
  def encode(%Game{} = game) do
    moves =
      Enum.map_join(Game.moves(game), fn {_color, {y, x}} ->
        <<String.downcase(Integer.to_string(y, 36))::binary,
          String.downcase(Integer.to_string(x, 36))::binary>>
      end)

    s = game.setting

    "2.#{s.mode}.#{s.level}.#{if(s.player == :black, do: 1, else: 2)}.#{s.assist}.#{s.speed}.#{if(s.end_anim, do: 1, else: 0)}.#{s.size}.#{if(game.undone, do: 1, else: 0)}.#{moves}"
  end

  @doc "Restores a game from a validated cookie value."
  def decode(value, picker) when is_binary(value) and byte_size(value) <= 864 do
    with true <- String.valid?(value),
         ["2", mode, level, player, assist, speed, anim, size, undone, moves] <-
           String.split(value, "."),
         {:ok, mode} <- decimal(mode),
         {:ok, level} <- decimal(level),
         {:ok, player} <- decimal(player),
         {:ok, assist} <- decimal(assist),
         {:ok, speed} <- decimal(speed),
         {:ok, anim} <- decimal(anim),
         {:ok, size} <- decimal(size),
         {:ok, undone} <- decimal(undone),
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
  end

  def decode(_, _), do: :error

  defp parse_moves(moves) do
    moves
    |> String.graphemes()
    |> Enum.chunk_every(2)
    |> Enum.reduce_while({:ok, []}, fn [y, x], {:ok, acc} ->
      case {Integer.parse(y, 36), Integer.parse(x, 36)} do
        {{yy, ""}, {xx, ""}} -> {:cont, {:ok, [{yy, xx} | acc]}}
        _ -> {:halt, :error}
      end
    end)
    |> case do
      {:ok, points} -> {:ok, Enum.reverse(points)}
      error -> error
    end
  end

  defp decimal(value) do
    if String.match?(value, ~r/\A[0-9]+\z/) do
      case Integer.parse(value) do
        {number, ""} -> {:ok, number}
        _ -> :error
      end
    else
      :error
    end
  end
end
