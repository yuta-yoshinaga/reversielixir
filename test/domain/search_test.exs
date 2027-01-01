defmodule ReversiElixir.Domain.SearchTest do
  use ExUnit.Case, async: true
  alias ReversiElixir.Domain.{Board, Search}

  test "budgets and opening ties match Go values" do
    assert Search.cpu_budget(0) == 300_000
    assert Enum.sum(Enum.map(0..63, &Search.cpu_budget/1)) <= 600_000
    assert Search.level_budget(3, 8, 300_000) == 6_400
    assert length(Search.best_moves(Board.new(8), :black, 100_000)) == 4
  end

  test "reply budget and level caps match the Rust values" do
    assert Enum.sum(Enum.map(0..399, &Search.cpu_budget/1)) <= 600_000
    assert Search.level_budget(3, 6, 300_000) == 3_600
    assert Search.level_budget(3, 16, 300_000) == 25_600
    assert Search.level_budget(3, 16, 1_000) == 1_000
    assert Search.level_budget(2, 8, 300_000) == 300_000
  end

  test "opening search returns all four tied move indexes" do
    assert length(Search.best_moves(Board.new(8), :black, 100_000)) == 4
  end

  test "shallow search takes each exposed corner on 6, 8, and 16 boards" do
    for size <- [6, 8, 16],
        line <- [
          [{0, 1}, {0, 2}],
          [{size - 2, size - 1}, {size - 3, size - 1}]
        ] do
      board =
        Enum.reduce(0..(size * size - 1), Board.new(size), fn i, b ->
          Board.force(b, {div(i, size), rem(i, size)}, nil)
        end)

      board =
        board |> Board.force(Enum.at(line, 0), :black) |> Board.force(Enum.at(line, 1), :white)

      assert Search.best_moves(board, :white, 1) == [0]
    end
  end

  test "a full board has no best move" do
    board =
      Enum.reduce(0..63, Board.new(8), fn i, b ->
        Board.force(b, {div(i, 8), rem(i, 8)}, :black)
      end)

    assert Search.best_moves(board, :white, 300_000) == []
  end

  test "search leaves its input board unchanged" do
    board = Board.new(8)
    before = board.cells
    Search.best_moves(board, :black, 1_000)
    assert board.cells == before
  end

  test "estimate ranks safer reference positions above exposed corner positions" do
    better = position([{3, 2, :white}, {3, 3, :black}, {3, 4, :white}, {5, 5, :black}])
    worse = position([{3, 2, :black}, {3, 3, :white}, {3, 4, :black}, {5, 5, :white}])
    assert Search.estimate(better, :black) > Search.estimate(worse, :black)
  end

  test "exact endgame search returns all and only maximum final difference moves" do
    {board, color} = endgame(Board.new(6), :black)
    moves = Board.legal_moves(board, color)

    outcomes =
      Enum.map(moves, fn move ->
        {:ok, next} = Board.play(board, move, color)
        {move, -final_difference(next, other(color))}
      end)

    maximum = outcomes |> Enum.map(&elem(&1, 1)) |> Enum.max()

    expected =
      outcomes
      |> Enum.with_index()
      |> Enum.filter(fn {{_, score}, _} -> score == maximum end)
      |> Enum.map(&elem(&1, 1))

    assert Search.best_moves(board, color, 300_000) == expected
  end

  test "search accepts the supported board-size range" do
    for size <- [6, 8, 16, 20] do
      assert length(Search.best_moves(Board.new(size), :black, 10)) == 4
    end
  end

  test "twenty seeded midgame positions match Rust at strong and fairly strong budgets" do
    references = [
      {6, 4, [0], [0]},
      {6, 6, [0], [0]},
      {6, 8, [2], [1]},
      {6, 10, [0], [0]},
      {6, 12, [1], [1]},
      {6, 14, [0, 7, 2], [0]},
      {6, 16, [1, 0, 2], [1]},
      {6, 18, [1], [1]},
      {6, 20, [2], [2]},
      {6, 22, [3], [1]},
      {8, 4, [2], [2]},
      {8, 6, [0], [0]},
      {8, 8, [2], [0]},
      {8, 10, [4], [0]},
      {8, 12, [3], [3]},
      {8, 14, [2], [2]},
      {8, 16, [2], [2]},
      {8, 18, [1], [4]},
      {8, 20, [3], [6]},
      {8, 22, [1], [1]}
    ]

    for {size, steps, strong, fairly_strong} <- references do
      {board, color} = opening_line(Board.new(size), :black, steps)

      actual_strong = Search.best_moves(board, color, Search.level_budget(2, size, 300_000))
      assert actual_strong == strong, "strong ref #{size}/#{steps}: #{inspect(actual_strong)}"

      assert Search.best_moves(board, color, Search.level_budget(3, size, 300_000)) ==
               fairly_strong,
             "fairly strong ref #{size}/#{steps}"
    end
  end

  defp opening_line(board, color, 0),
    do: {board, if(Board.legal_moves(board, color) == [], do: other(color), else: color)}

  defp opening_line(board, color, steps) do
    case Board.legal_moves(board, color) do
      [point | _] ->
        {:ok, next} = Board.play(board, point, color)
        opening_line(next, other(color), steps - 1)

      [] ->
        opening_line(board, other(color), steps - 1)
    end
  end

  defp other(:black), do: :white
  defp other(:white), do: :black

  defp position(stones) do
    board =
      Enum.reduce(0..63, Board.new(8), fn i, b -> Board.force(b, {div(i, 8), rem(i, 8)}, nil) end)

    Enum.reduce(stones, board, fn {y, x, color}, b -> Board.force(b, {y, x}, color) end)
  end

  defp endgame(board, color) do
    if Enum.count(Tuple.to_list(board.cells), &is_nil/1) <= 5 do
      color = if Board.legal_moves(board, color) == [], do: other(color), else: color
      {board, color}
    else
      case Board.legal_moves(board, color) do
        [point | _] ->
          {:ok, next} = Board.play(board, point, color)
          endgame(next, other(color))

        [] ->
          endgame(board, other(color))
      end
    end
  end

  defp final_difference(board, color) do
    case Board.legal_moves(board, color) do
      [] ->
        if Board.legal_moves(board, other(color)) == [],
          do: Board.stones(board, color) - Board.stones(board, other(color)),
          else: -final_difference(board, other(color))

      moves ->
        moves
        |> Enum.map(fn point ->
          {:ok, next} = Board.play(board, point, color)
          -final_difference(next, other(color))
        end)
        |> Enum.max()
    end
  end
end
