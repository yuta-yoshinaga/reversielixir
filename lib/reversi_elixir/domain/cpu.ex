defmodule ReversiElixir.Domain.Cpu do
  @moduledoc false
  alias ReversiElixir.Domain.{Board, Search}

  def choose(board, level, color, budget, picker) do
    moves = Board.legal_moves(board, color)
    if moves == [], do: nil, else: choose_nonempty(board, level, color, budget, picker, moves)
  end

  defp choose_nonempty(_b, 0, _c, _budget, picker, moves),
    do: Enum.at(moves, picker.(length(moves)))

  defp choose_nonempty(board, level, color, budget, picker, moves) when level in [2, 3] do
    _initial = picker.(length(moves))
    best = Search.best_moves(board, color, Search.level_budget(level, board.size, budget))
    Enum.at(moves, picker.(length(best)))
  end

  defp choose_nonempty(board, 1, color, _budget, picker, moves) do
    all = Board.stones(board, if(color == :black, do: :white, else: :black))

    if Enum.any?(moves, &(Board.count(board, &1, color) == all)) do
      moves |> Enum.filter(&(Board.count(board, &1, color) == all)) |> List.last()
    else
      {near, regular} = Enum.split_with(moves, &(Board.edge_tier(board, &1) == 1))
      candidates = if regular == [], do: near, else: regular

      fallback =
        if Enum.any?(candidates, &(Board.mark(board, &1, color) == 2)),
          do: candidates |> Enum.filter(&(Board.mark(board, &1, color) == 2)) |> List.last(),
          else: Enum.at(candidates, picker.(length(candidates)))

      preferred =
        if regular == [],
          do: nil,
          else:
            Enum.find_value([0, 2, 3], fn tier ->
              regular |> Enum.filter(&(Board.edge_tier(board, &1) == tier)) |> List.last()
            end)

      preferred || fallback
    end
  end
end
