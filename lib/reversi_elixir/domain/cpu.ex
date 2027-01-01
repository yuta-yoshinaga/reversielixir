defmodule ReversiElixir.Domain.Cpu do
  @moduledoc "Selects legal CPU moves at each difficulty level."
  alias ReversiElixir.Domain.{Board, Search}

  @doc "Chooses a move and uses the picker for the level's random choices."
  def choose(board, level, color, budget, picker) do
    moves = Board.legal_moves(board, color)
    if moves == [], do: nil, else: choose_nonempty(board, level, color, budget, picker, moves)
  end

  defp choose_nonempty(_b, 0, _c, _budget, picker, moves),
    do: Enum.at(moves, picker.(length(moves)))

  defp choose_nonempty(board, level, color, budget, picker, moves) when level in [2, 3] do
    picker.(length(moves))
    best = Search.best_moves(board, color, Search.level_budget(level, board.size, budget))
    Enum.at(moves, Enum.at(best, picker.(length(best))))
  end

  defp choose_nonempty(board, 1, color, _budget, picker, moves) do
    picker.(length(moves))
    all = Board.stones(board, if(color == :black, do: :white, else: :black))

    if Enum.any?(moves, &(Board.count(board, &1, color) == all)) do
      moves |> Enum.filter(&(Board.count(board, &1, color) == all)) |> List.last()
    else
      {near, regular} = Enum.split_with(moves, &(Board.edge_tier(board, &1) == 1))
      candidates = if regular == [], do: near, else: regular

      fallback =
        case Enum.find(Enum.reverse(candidates), &(Board.mark(board, &1, color) == 2)) do
          nil -> Enum.at(candidates, picker.(length(candidates)))
          point -> point
        end

      preferred =
        if regular == [],
          do: Enum.find(Enum.reverse(near), &Board.check_edge(board, color, &1)),
          else:
            Enum.find_value([0, 2, 3], fn tier ->
              regular |> Enum.filter(&(Board.edge_tier(board, &1) == tier)) |> List.last()
            end)

      preferred || fallback
    end
  end
end
