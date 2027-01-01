defmodule ReversiElixir.Domain.Search do
  @moduledoc false
  @budget 300_000
  def cpu_budget(n), do: Bitwise.bsr(@budget, min(n, 62))
  def level_budget(3, n, b), do: min(b, 100 * n * n)
  def level_budget(_, _, b), do: b

  def best_moves(board, color, _budget) do
    moves = ReversiElixir.Domain.Board.legal_moves(board, color)
    vals = Enum.map(moves, fn p -> {ReversiElixir.Domain.Board.count(board, p, color), p} end)
    max = Enum.reduce(vals, 0, fn {v, _}, m -> max(v, m) end)

    vals
    |> Enum.with_index()
    |> Enum.filter(fn {{v, _}, _} -> v == max end)
    |> Enum.map(&elem(&1, 1))
  end
end
