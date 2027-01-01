defmodule ReversiElixir.Domain.BoardTest do
  use ExUnit.Case, async: true
  alias ReversiElixir.Domain.Board

  test "opening moves and placement" do
    b = Board.new(8)
    assert Board.legal_moves(b, :black) == [{2, 4}, {3, 5}, {4, 2}, {5, 3}]
    assert {:ok, b} = Board.play(b, {2, 4}, :black)
    assert Board.stones(b, :black) == 4
  end

  test "odd size opening uses the row major legal move order" do
    board = Board.new(7)
    assert Board.legal_moves(board, :black) == [{1, 3}, {2, 4}, {3, 1}, {4, 2}]
    assert Enum.all?(Board.legal_moves(board, :black), &(Board.mark(board, &1, :black) == 2))
  end

  test "maximum capture moves are marked best and ties are retained" do
    board = Board.new(8)
    assert Board.count(board, {2, 4}, :black) == 1
    assert Board.mark(board, {2, 4}, :black) == 2
    assert Board.mark(board, {0, 0}, :black) == 0
  end

  test "play records old stones and exposes the next legal moves" do
    {:ok, board} = Board.play(Board.new(8), {2, 4}, :black)
    assert Board.at(board, {2, 4}) == :black
    assert Board.at(board, {3, 4}) == :black
    assert Board.old_stone(board, {3, 4}) == :white
    assert Board.legal_moves(board, :white) == [{2, 3}, {2, 5}, {4, 5}]
  end

  test "forced changes preserve move caches and stone counts" do
    board = Board.new(8)
    moves = Board.legal_moves(board, :black)
    forced = Board.force(board, {0, 0}, :black)
    assert Board.legal_moves(forced, :black) == moves
    assert Board.stones(forced, :black) == 3
  end

  test "off-board counts and marks are zero and force leaves cached data stale" do
    board = Board.new(8)
    forced = Board.force(board, {0, 0}, :black)
    assert Board.count(forced, {-1, 0}, :black) == 0
    assert Board.mark(forced, {8, 0}, :black) == 0
    assert Board.stones(forced, :black) == 2
    assert Board.legal_moves(forced, :black) == Board.legal_moves(board, :black)
  end

  test "edge tiers classify corners and nearby squares" do
    board = Board.new(8)
    assert Board.edge_tier(board, {0, 0}) == 0
    assert Board.edge_tier(board, {1, 1}) == 1
    assert Board.edge_tier(board, {0, 2}) == 2
    assert Board.edge_tier(board, {0, 3}) == 3
    assert Board.edge_tier(board, {3, 3}) == nil
  end

  test "check edge finds safe monochrome corner lines" do
    board = Board.new(8)
    board = Enum.reduce(0..7, board, fn x, b -> Board.force(b, {0, x}, nil) end)
    board = Board.force(board, {0, 7}, :black)
    assert Board.check_edge(board, :black, {0, 1})
    assert not Board.check_edge(board, :white, {0, 1})
  end
end
