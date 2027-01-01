defmodule ReversiElixir.Domain.BoardTest do
  use ExUnit.Case, async: true
  alias ReversiElixir.Domain.Board

  test "opening moves and placement" do
    b = Board.new(8)
    assert Board.legal_moves(b, :black) == [{2, 4}, {3, 5}, {4, 2}, {5, 3}]
    assert {:ok, b} = Board.play(b, {2, 4}, :black)
    assert Board.stones(b, :black) == 4
  end
end
