defmodule ReversiElixir.Domain.Game do
  @moduledoc "Runs a Reversi game and records page events."
  alias ReversiElixir.Domain.{Board, Cpu, Search, Setting}

  defstruct setting: nil,
            board: nil,
            turn: :black,
            moves: [],
            undone: false,
            ended: false,
            events: [],
            picker: nil

  @doc "Creates a default game with no pending events."
  def new(picker) do
    g = %__MODULE__{setting: %Setting{}, board: Board.new(8), picker: picker}
    reset(g) |> Map.put(:events, [])
  end

  @doc "Rebuilds an unfinished game from a sequence of points."
  def replay(setting, points, undone?, picker) do
    with :ok <- Setting.validate(setting), do: replay_start(setting, points, undone?, picker)
  end

  defp replay_start(setting, points, undone?, picker) do
    g = %__MODULE__{setting: setting, board: Board.new(setting.size), picker: picker}

    Enum.reduce_while(Enum.with_index(points), {:ok, g, :black}, fn {p, i}, {:ok, acc, turn} ->
      turn = if Board.legal_moves(acc.board, turn) == [], do: other(turn), else: turn

      case place(acc, turn, p) do
        {:ok, next} -> {:cont, {:ok, next, other(turn)}}
        _ -> {:halt, {:error, {:illegal_move, i + 1}}}
      end
    end)
    |> case do
      {:ok, g, turn} ->
        turn = if Board.legal_moves(g.board, turn) == [], do: other(turn), else: turn

        if (setting.mode == 0 and turn != setting.player) or
             Board.legal_moves(g.board, turn) == [],
           do: {:error, :invalid_position},
           else: {:ok, %{g | turn: turn, undone: undone?}}

      error ->
        error
    end
  end

  @doc "Starts a new game with validated settings."
  def start(g, s) do
    case Setting.validate(s) do
      :ok -> {:ok, reset(%{g | setting: s})}
      e -> e
    end
  end

  @doc "Resets the game and draws the initial board."
  def reset(g) do
    b = Board.new(g.setting.size)
    turn = if g.setting.mode == 0, do: g.setting.player, else: :black
    g = %{g | board: b, moves: [], turn: turn, ended: false, undone: false, events: []}

    g = if turn == :white, do: play_cpu_opening(g), else: g

    draw_game(g, g.setting.assist == 1)
  end

  defp play_cpu_opening(g) do
    moves = Board.legal_moves(g.board, :black)
    p = pick_move(moves, g.picker.(length(moves)))
    {:ok, next} = place(g, :black, p)
    next
  end

  defp pick_move([move | _], 0), do: move
  defp pick_move([_ | rest], index), do: pick_move(rest, index - 1)

  @doc "Updates display settings and redraws a compatible game."
  def continue_with(g, s) do
    if g.ended or
         Enum.any?(
           [:mode, :level, :player, :size],
           &(Map.fetch!(g.setting, &1) != Map.fetch!(s, &1))
         ), do: :error, else: {:ok, redraw(%{g | setting: s})}
  end

  @doc "Redraws the current board and its result, if ended."
  def redraw(g) do
    if g.ended,
      do: draw_game(g, false) |> emit({:result}),
      else: draw_game(g, g.setting.assist == 1)
  end

  @doc "Plays a move for the current player."
  def play(g, y, x) do
    g =
      if g.ended do
        g
      else
        case if(Board.mark(g.board, {y, x}, g.turn) == 0,
               do: {:error, :illegal},
               else: place(g, g.turn, {y, x})
             ) do
          {:ok, next} -> after_play(next, {y, x})
          _ -> emit(g, {:dialog, "エラー", "そのマスには置けません。"})
        end
      end

    emit(g, {:moves})
  end

  @doc "Takes back the last move or CPU exchange and redraws the board."
  def undo(g) do
    case moves_to_keep(g) do
      nil ->
        redraw(g)

      keep ->
        points = g.moves |> Enum.reverse() |> Enum.take(keep) |> Enum.map(&elem(&1, 1))
        {:ok, n} = replay(g.setting, points, true, g.picker)
        redraw(n)
    end
  end

  defp moves_to_keep(%{ended: true}), do: nil

  defp moves_to_keep(%{moves: [], setting: %{mode: 1}}), do: nil

  defp moves_to_keep(%{moves: moves, setting: %{mode: 1}}), do: length(moves) - 1

  defp moves_to_keep(g) do
    g.moves
    |> Enum.reverse()
    |> Enum.with_index()
    |> Enum.filter(fn {{color, _}, _} -> color == g.turn end)
    |> List.last()
    |> case do
      nil -> nil
      {_, index} -> index
    end
  end

  @doc "Returns pending events in order and clears them."
  def take_events(g), do: {Enum.reverse(g.events), %{g | events: []}}

  @doc "Returns recorded moves in chronological order."
  def moves(g), do: Enum.reverse(g.moves)

  defp after_play(g, p) do
    g = if g.setting.assist == 1, do: draw_all(g, false), else: g
    g = draw(g, p)
    g = emit(g, {:last, p})
    g = draw_changes(g)
    next = other(g.turn)

    cond do
      over?(g) ->
        finish(g) |> emit({:wait, 0})

      Board.legal_moves(g.board, next) == [] ->
        g = emit(g, {:dialog, "", pass_text(g, next)})
        g = if g.setting.assist == 1, do: draw_all(g, true), else: g
        emit(g, {:wait, 0})

      g.setting.mode == 0 ->
        cpu_turn(emit(g, {:wait, Setting.play_cpu_interval(g.setting)}), next, 0)

      true ->
        g = %{g | turn: next}
        g = if g.setting.assist == 1, do: draw_all(g, true), else: g
        emit(draw_changes(g), {:wait, 0})
    end
  end

  defp cpu_turn(g, color, n) do
    case Cpu.choose(g.board, g.setting.level, color, Search.cpu_budget(n), g.picker) do
      nil ->
        g

      p ->
        {:ok, g} = place(g, color, p)
        g = draw(g, p)
        g = emit(g, {:last, p})
        g = draw_changes(g)
        g = if g.setting.assist == 1, do: draw_all(g, true), else: g

        cond do
          over?(g) ->
            finish(g)

          Board.legal_moves(g.board, g.turn) == [] ->
            emit(g, {:dialog, "", pass_text(g, g.turn)}) |> cpu_turn(color, n + 1)

          true ->
            g
        end
    end
  end

  defp finish(g) do
    g = %{g | ended: true}
    g = if g.setting.end_anim, do: animate_end(g), else: g
    g = emit(g, {:wait, 0}) |> emit({:result})
    if g.setting.end_anim, do: show_turn(g), else: g
  end

  defp animate_end(g) do
    black = Board.stones(g.board, :black)
    white = Board.stones(g.board, :white)
    g = g |> emit({:col, ""}) |> emit({:score, ""}) |> emit({:wait, g.setting.end_interval})

    g =
      for y <- 0..(g.board.size - 1), x <- 0..(g.board.size - 1), reduce: g do
        acc -> %{acc | board: Board.force(acc.board, {y, x}, nil)}
      end

    g = draw_all(g, false) |> emit({:last, nil})
    n = g.board.size

    Enum.reduce(0..(n * n - 1), {g, black, white}, fn i, {acc, b, w} ->
      if b == 0 and w == 0 do
        {acc, b, w}
      else
        p = {div(i, n), rem(i, n)}
        {acc, b, w} = if b > 0, do: {force_draw(acc, p, :black), b - 1, w}, else: {acc, b, w}
        mirror = {n - 1 - elem(p, 0), n - 1 - elem(p, 1)}
        {acc, b, w} = if w > 0, do: {force_draw(acc, mirror, :white), b, w - 1}, else: {acc, b, w}
        {emit(acc, {:wait, Setting.end_draw_interval(acc.setting)}), b, w}
      end
    end)
    |> elem(0)
  end

  defp force_draw(g, p, color) do
    board = Board.force(g.board, p, color)
    emit(%{g | board: board}, {:draw, p, Board.at(board, p), 0, 0})
  end

  defp place(g, color, p) do
    case Board.play(g.board, p, color) do
      {:ok, b} ->
        {:ok,
         %{
           g
           | board: b,
             moves: [{color, p} | g.moves],
             turn: g.turn
         }}

      e ->
        e
    end
  end

  defp over?(g),
    do: Board.legal_moves(g.board, :black) == [] and Board.legal_moves(g.board, :white) == []

  defp pass_text(g, color) do
    cond do
      g.setting.mode == 0 and color == g.turn -> "あなたはパスです。"
      g.setting.mode == 0 -> "CPUはパスです。"
      true -> "プレイヤー#{num(color)}はパスです。"
    end
  end

  defp other(:black), do: :white
  defp other(:white), do: :black

  defp draw_game(g, assist),
    do:
      g
      |> draw_all(true)
      |> draw_all(assist)
      |> emit({
        :last,
        if(g.moves == [] or (g.ended and g.setting.end_anim),
          do: nil,
          else: elem(hd(g.moves), 1)
        )
      })
      |> emit({:moves})
      |> show_turn()

  defp draw_all(g, marks) do
    for y <- 0..(g.board.size - 1), x <- 0..(g.board.size - 1), reduce: g do
      acc ->
        p = {y, x}
        mark = if marks, do: Board.mark(acc.board, p, acc.turn), else: 0

        emit(
          acc,
          {:draw, p, Board.at(acc.board, p), mark,
           if(mark == 0, do: 0, else: Board.count(acc.board, p, acc.turn))}
        )
    end
  end

  defp draw(g, p) do
    mark = Board.mark(g.board, p, g.turn)
    emit(g, {:draw, p, Board.at(g.board, p), mark, Board.count(g.board, p, g.turn)})
  end

  defp draw_changes(g) do
    g =
      for y <- 0..(g.board.size - 1), x <- 0..(g.board.size - 1), reduce: g do
        acc ->
          p = {y, x}
          i = y * acc.board.size + x

          if elem(acc.board.cells, i) != elem(acc.board.old, i) do
            acc |> emit({:wait, Setting.play_draw_interval(acc.setting)}) |> draw(p)
          else
            acc
          end
      end

    show_turn(g)
  end

  defp show_turn(g),
    do:
      g
      |> emit(
        {:col,
         if(g.setting.mode == 0,
           do: "あなたはプレイヤー#{num(g.turn)}です ",
           else: "プレイヤー#{num(g.turn)}の番です "
         )}
      )
      |> emit(
        {:score,
         "プレイヤー1 = #{Board.stones(g.board, :black)} プレイヤー2 = #{Board.stones(g.board, :white)}"}
      )

  defp num(:black), do: 1
  defp num(:white), do: 2

  defp emit(g, {:moves}), do: show_moves(g)
  defp emit(g, {:result}), do: show_result(g)
  defp emit(g, e), do: %{g | events: [e | g.events]}

  defp show_moves(g) do
    text =
      g.moves
      |> Enum.reverse()
      |> Enum.map_join(" ", fn {c, {y, x}} -> "#{num(c)}#{<<?a + x>>}#{y + 1}" end)

    emit(g, {:moves, text, moves_to_keep(g) != nil})
  end

  defp show_result(g) do
    b = Board.stones(g.board, :black)
    w = Board.stones(g.board, :white)

    win =
      cond do
        b > w -> :black
        w > b -> :white
        true -> nil
      end

    msg =
      cond do
        win == nil -> "引き分けです。"
        g.setting.mode == 1 -> "プレイヤー#{num(win)}の勝ちです。"
        win == g.turn -> "あなたの勝ちです。"
        true -> "あなたの負けです。"
      end

    msg = if g.setting.mode == 0 and g.undone, do: msg <> "\n待ったを使ったので、戦績には数えません。", else: msg

    g
    |> emit(
      {:result, win, if(g.setting.mode == 0 and not g.undone, do: g.turn, else: nil),
       if(g.setting.mode == 0 and not g.undone, do: g.setting.level, else: nil)}
    )
    |> emit({:dialog, "ゲーム終了", "プレイヤー1 = #{b} プレイヤー2 = #{w}\n#{msg}"})
  end
end
