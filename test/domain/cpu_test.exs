defmodule ReversiElixir.Domain.CpuTest do
  use ExUnit.Case, async: true
  alias ReversiElixir.Domain.{Board, Cpu}

  defp picker(value \\ 0) do
    fn n ->
      send(self(), {:pick, n})
      min(value, n - 1)
    end
  end

  defp p(y, x), do: {y, x}

  defp finish_game(board, color, passes) when passes == 2, do: {board, color}

  defp finish_game(board, color, passes) do
    case Board.legal_moves(board, color) do
      [point | _] ->
        {:ok, next} = Board.play(board, point, color)
        finish_game(next, other(color), 0)

      [] ->
        finish_game(board, other(color), passes + 1)
    end
  end

  defp other(:black), do: :white
  defp other(:white), do: :black

  test "weak picks once and a no-move position never calls the picker" do
    assert Cpu.choose(Board.new(8), 0, :black, 1, picker(2)) == p(4, 2)
    assert_received {:pick, 4}

    board = Board.new(6)
    {board, color} = finish_game(board, :black, 0)

    assert Cpu.choose(board, 0, color, 1, picker()) == nil
    refute_received {:pick, _}
  end

  test "normal chooses the last maximum capture and consumes initial pick" do
    assert Cpu.choose(Board.new(8), 1, :black, 1, picker()) == p(5, 3)
    assert_received {:pick, 4}
    refute_received {:pick, _}
  end

  test "normal takes all opposing stones before preference and still picks fallback" do
    board = position([p(1, 2), p(2, 3)], [p(1, 3), p(1, 4)])
    assert Board.legal_moves(board, :black) == [p(0, 3), p(0, 5), p(1, 5)]
    assert Cpu.choose(board, 1, :black, 1, picker()) == p(1, 5)
    assert_received {:pick, 3}
  end

  test "strong uses initial and best candidate picks" do
    assert Cpu.choose(Board.new(8), 2, :black, 100_000, picker()) in Board.legal_moves(
             Board.new(8),
             :black
           )

    assert_received {:pick, 4}
    assert_received {:pick, 4}
  end

  test "normal prefers a corner" do
    assert_normal([p(0, 2), p(2, 6)], [p(0, 1), p(2, 4), p(2, 5)], [p(0, 0), p(2, 3)], p(0, 0))
  end

  test "normal prefers an edge" do
    assert_normal([p(0, 5), p(2, 6)], [p(0, 4), p(2, 4), p(2, 5)], [p(0, 3), p(2, 3)], p(0, 3))
  end

  test "normal leaves the corner neighbor for an inner move" do
    assert_normal([p(0, 4), p(2, 6)], [p(0, 2), p(0, 3), p(2, 5)], [p(0, 1), p(2, 4)], p(2, 4))
  end

  test "normal uses check_edge when only corner neighbors are legal" do
    assert_normal([p(0, 3)], [p(0, 2), p(7, 7)], [p(0, 1)], p(0, 1))
  end

  defp assert_normal(black, white, legal, expected) do
    board = position(black, white)
    assert Board.legal_moves(board, :black) == legal
    assert Cpu.choose(board, 1, :black, 1, picker()) == expected
    n = length(legal)
    assert_received {:pick, ^n}
  end

  defp position(black, white) do
    board =
      Enum.reduce(0..63, Board.new(8), fn i, b -> Board.force(b, {div(i, 8), rem(i, 8)}, nil) end)

    board = Enum.reduce(black, board, &Board.force(&2, &1, :black))
    board = Enum.reduce(white, board, &Board.force(&2, &1, :white))
    {:ok, board} = Board.play(board, p(5, 3), :black)
    board
  end
end
