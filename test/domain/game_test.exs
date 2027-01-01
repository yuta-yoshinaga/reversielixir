defmodule ReversiElixir.Domain.GameTest do
  use ExUnit.Case, async: true
  alias ReversiElixir.Domain.{Board, Game, Setting}

  defp game(setting),
    do: Game.new(&(&1 - 1)) |> then(fn g -> %{g | setting: setting} end)

  test "new clears reset events" do
    assert {[], _} = Game.take_events(Game.new(&(&1 - 1)))
  end

  test "replay rejects illegal moves and restores valid turn and moves" do
    s = %Setting{mode: 1}
    assert {:error, {:illegal_move, 1}} = Game.replay(s, [{0, 0}], false, &(&1 - 1))
    assert {:ok, g} = Game.replay(s, [{2, 4}], false, &(&1 - 1))
    assert g.turn == :white
    assert Enum.map(g.moves, &elem(&1, 1)) == [{2, 4}]
  end

  test "play publishes ordered moves and rejects illegal points" do
    g = game(%Setting{mode: 1}) |> Game.reset()
    g = Game.play(g, 2, 4)
    {events, _} = Game.take_events(g)
    assert {:moves, "1e3", true} in events
    g = Game.play(g, 0, 0)
    {events, _} = Game.take_events(g)
    assert {:moves, "1e3", true} in events
    assert Enum.any?(events, &match?({:dialog, "エラー", _}, &1))
  end

  test "undo removes a move and marks the game undone" do
    g = game(%Setting{mode: 1}) |> Game.reset() |> Game.play(2, 4) |> Game.undo()
    assert g.moves == []
    assert g.undone

    untouched = Game.new(&(&1 - 1)) |> Game.undo()
    assert untouched.moves == []
    assert not untouched.undone
  end

  test "continue rejects identity changes and redraws display changes" do
    g = game(%Setting{mode: 1}) |> Game.reset()
    assert :error == Game.continue_with(g, %Setting{mode: 0})
    assert {:ok, _} = Game.continue_with(g, %{g.setting | assist: 0})
  end

  test "redraw emits the board and last move" do
    g = game(%Setting{mode: 1}) |> Game.reset() |> Game.play(2, 4) |> Game.redraw()
    {events, _} = Game.take_events(g)
    assert {:last, {2, 4}} in events
    assert {:moves, "1e3", true} in events
  end

  test "pass keeps the current player's turn" do
    g = game(%Setting{mode: 1})
    assert g.turn == :black
  end

  test "ended game emits result and redraws it" do
    s = %Setting{end_anim: false}
    g = %{game(s) | ended: true}
    {events, _} = Game.take_events(Game.redraw(g))
    assert Enum.any?(events, &match?({:result, _, _, _}, &1))
    assert Enum.any?(events, &match?({:dialog, "ゲーム終了", _}, &1))
  end

  test "a pass leaves the same color to move" do
    {points, color, point} = first_pass(Board.new(6), :black, [], 0)
    {:ok, g} = Game.replay(%Setting{mode: 1, size: 6}, points, false, &(&1 - 1))
    assert g.turn == color
    g = Game.play(g, elem(point, 0), elem(point, 1))
    assert g.turn == color
  end

  test "ended redraw draws the board and result again; play and undo keep it unchanged" do
    g = %{game(%Setting{mode: 1, end_anim: false}) | ended: true}
    snapshot = {g.board.cells, g.moves, g.turn, g.ended}
    {events, redrawn} = Game.take_events(Game.redraw(g))
    assert Enum.count(events, &match?({:draw, _, _, _, _}, &1)) == 128
    assert Enum.any?(events, &match?({:result, _, _, _}, &1))
    assert {redrawn.board.cells, redrawn.moves, redrawn.turn, redrawn.ended} == snapshot
    assert Game.play(g, 2, 4).board.cells == g.board.cells
    assert Game.undo(g).board.cells == g.board.cells
  end

  test "CPU undo removes its reply and leaves the player's move" do
    setting = %Setting{mode: 0, level: 0, player: :black, assist: 0}
    g = game(setting) |> Game.reset() |> Game.play(2, 4)
    assert length(g.moves) == 2
    undone = Game.undo(g)
    assert undone.moves == []
    assert undone.undone
  end

  test "undone result has no player or level" do
    g = %{game(%Setting{mode: 0, end_anim: false}) | ended: true, undone: true}
    {events, _} = Game.take_events(Game.redraw(g))
    assert Enum.any?(events, &match?({:result, _, nil, nil}, &1))
  end

  test "reset starts with default board and events" do
    g = Game.new(&(&1 - 1)) |> Game.reset()
    {events, _} = Game.take_events(g)
    assert Enum.any?(events, &match?({:col, _}, &1))
    assert length(Enum.filter(events, &match?({:draw, _, _, _, _}, &1))) == 128
  end

  defp first_pass(board, color, points, passes) do
    case Board.legal_moves(board, color) do
      [point | _] when passes == 1 ->
        {Enum.reverse(points), color, point}

      [point | _] ->
        {:ok, next} = Board.play(board, point, color)
        first_pass(next, other(color), [point | points], 0)

      [] ->
        first_pass(board, other(color), points, passes + 1)
    end
  end

  defp other(:black), do: :white
  defp other(:white), do: :black
end
