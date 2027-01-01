defmodule ReversiElixir.Domain.Search do
  import Bitwise
  alias ReversiElixir.Domain.Board
  @moduledoc "Budgeted alpha-beta search for CPU moves."
  @budget 300_000
  @infinity 1 <<< 30
  @stone_value 100_000

  @doc "Returns the shrinking budget for a CPU reply."
  def cpu_budget(n), do: Bitwise.bsr(@budget, min(n, 62))

  @doc "Applies the fairly strong level's board size cap."
  def level_budget(3, n, b), do: min(b, 100 * n * n)
  def level_budget(_, _, b), do: b

  @doc "Returns indexes of legal moves tied for the best completed search."
  def best_moves(board, color, budget) do
    size = board.size
    width = size + 2
    padded = :erlang.make_tuple(width * width, nil)
    padded = copy_cells(board.cells, padded, size, width, 0)
    squares = make_squares(size, width, 0, []) |> Enum.sort_by(fn {_, v, _} -> -v end)
    moves = Board.legal_moves(board, color) |> Enum.map(fn {y, x} -> (y + 1) * width + x + 1 end)
    state = {padded, width, List.to_tuple(squares), [], budget, false}

    {best, _state} =
      if moves == [],
        do: {[], state},
        else:
          best_depth(
            state,
            moves,
            color,
            0,
            empty_count(state, 0, 0),
            [],
            Enum.to_list(0..(length(moves) - 1))
          )

    best
  end

  defp copy_cells(cells, dest, size, width, i) when i < size * size do
    y = div(i, size)
    x = rem(i, size)
    copy_cells(cells, put_elem(dest, (y + 1) * width + x + 1, elem(cells, i)), size, width, i + 1)
  end

  defp copy_cells(_, dest, _, _, _), do: dest

  defp make_squares(size, width, i, acc) when i < size * size do
    y = div(i, size)
    x = rem(i, size)
    dy = min(y, size - 1 - y)
    dx = min(x, size - 1 - x)
    near = min(dy, dx)
    far = max(dy, dx)
    at = (y + 1) * width + x + 1
    {value, corner} = square_data(far, near, y, x, dy, dx, size, width)
    make_squares(size, width, i + 1, [{at, value, corner} | acc])
  end

  defp make_squares(_, _, _, acc), do: Enum.reverse(acc)

  defp empty_count(state, i, n) when i >= tuple_size(elem(state, 2)), do: n

  defp empty_count(state, i, n) do
    {at, _, _} = elem(elem(state, 2), i)
    empty_count(state, i + 1, if(elem(elem(state, 0), at) == nil, do: n + 1, else: n))
  end

  defp square_data(0, _, _, _, _, _, _, _), do: {100, nil}

  defp square_data(1, 1, y, x, dy, dx, size, width),
    do: {-50, if(y > dy, do: size, else: 1) * width + if(x > dx, do: size, else: 1)}

  defp square_data(1, _, y, x, dy, dx, size, width),
    do: {-25, if(y > dy, do: size, else: 1) * width + if(x > dx, do: size, else: 1)}

  defp square_data(_, 0, _, _, _, _, _, _), do: {8, nil}
  defp square_data(_, 1, _, _, _, _, _, _), do: {-2, nil}
  defp square_data(_, _, _, _, _, _, _, _), do: {1, nil}

  defp best_depth(state, _moves, _color, depth, empty, best, _order) when depth >= empty,
    do: {best, state}

  defp best_depth(state, moves, color, depth, empty, best, order) do
    {equal, state, _value} = root_moves(state, moves, color, depth, 0, -@infinity, [], order)
    order = reorder(equal, order, [])
    next_best = if elem(state, 5) and depth > 0, do: best, else: equal

    if elem(state, 5),
      do: {next_best, state},
      else: best_depth(state, moves, color, depth + 1, empty, next_best, order)
  end

  defp root_moves(state, moves, _color, _depth, i, value, equal, _order) when i >= length(moves),
    do: {Enum.reverse(equal), state, value}

  defp root_moves(state, moves, color, depth, i, value, equal, order) do
    index = Enum.at(order, i)
    at = Enum.at(moves, index)
    mark = length(elem(state, 3))
    {played, state} = play(state, at, color)

    {score0, state} =
      if played,
        do: search(state, other(color), depth, -@infinity, -(value - 1)),
        else: {0, state}

    state = if played, do: undo(state, at, color, mark), else: state
    score = -score0

    if elem(state, 5) and depth > 0 do
      {equal, state, value}
    else
      {value, equal} =
        cond do
          score > value -> {score, [index]}
          score == value -> {value, [index | equal]}
          true -> {value, equal}
        end

      root_moves(state, moves, color, depth, i + 1, value, equal, order)
    end
  end

  defp reorder(best, old, acc) when best == [],
    do: Enum.reverse(acc) ++ Enum.reject(old, &(&1 in acc))

  defp reorder(best, old, acc), do: reorder(tl(best), old, [hd(best) | acc])

  defp search(state, color, 0, _alpha, _beta), do: estimate(state, color)

  defp search(state, color, depth, alpha, beta) do
    state = spend(state)

    if elem(state, 5),
      do: {0, state},
      else: search_squares(state, color, depth, alpha, beta, 0, -@infinity, false)
  end

  defp search_squares(state, color, depth, alpha, beta, i, value, moved)
       when i >= tuple_size(elem(state, 2)) do
    if moved do
      {value, state}
    else
      if can_move(state, other(color)) do
        {score, state} = search(state, other(color), depth, -beta, -alpha)
        {-score, state}
      else
        {stones(state, color) * @stone_value, state}
      end
    end
  end

  defp search_squares(state, color, depth, alpha, beta, i, value, moved) do
    {at, _, _} = elem(elem(state, 2), i)
    mark = length(elem(state, 3))
    empty = elem(elem(state, 0), at) == nil
    {played, state} = if empty, do: play(state, at, color), else: {false, state}

    if not played do
      search_squares(state, color, depth, alpha, beta, i + 1, value, moved)
    else
      {child, state} = search(state, other(color), depth - 1, -beta, -alpha)
      state = undo(state, at, color, mark)

      if elem(state, 5) do
        {0, state}
      else
        next = max(value, -child)
        alpha = max(alpha, next)

        if alpha >= beta,
          do: {next, state},
          else: search_squares(state, color, depth, alpha, beta, i + 1, next, true)
      end
    end
  end

  defp spend(state) do
    budget = elem(state, 4) - tuple_size(elem(state, 2))
    put_elem(put_elem(state, 4, budget), 5, elem(state, 5) or budget < 0)
  end

  defp estimate(state, color) do
    state = spend(state)
    estimate_squares(state, color, 0, 0, 0, 0)
  end

  defp estimate_squares(state, color, i, value, own, opponent)
       when i >= tuple_size(elem(state, 2)) do
    score =
      if own == 0 and opponent == 0,
        do: stones(state, color) * @stone_value,
        else: value + 6 * (own - opponent)

    {score, state}
  end

  defp estimate_squares(state, color, i, value, own, opponent) do
    {at, base, corner} = elem(elem(state, 2), i)

    case elem(elem(state, 0), at) do
      nil ->
        estimate_squares(
          state,
          color,
          i + 1,
          value,
          own + bool(legal(state, at, color)),
          opponent + bool(legal(state, at, other(color)))
        )

      ^color ->
        estimate_squares(
          state,
          color,
          i + 1,
          value + square_value(state, base, corner),
          own,
          opponent
        )

      _ ->
        estimate_squares(
          state,
          color,
          i + 1,
          value - square_value(state, base, corner),
          own,
          opponent
        )
    end
  end

  defp square_value(_state, value, nil), do: value

  defp square_value(state, value, corner),
    do: if(elem(elem(state, 0), corner) == nil, do: value, else: 8)

  defp stones(state, color), do: stones_squares(state, color, 0, 0)
  defp stones_squares(state, _color, i, sum) when i >= tuple_size(elem(state, 2)), do: sum

  defp stones_squares(state, color, i, sum) do
    {at, _, _} = elem(elem(state, 2), i)

    n =
      case elem(elem(state, 0), at) do
        nil -> 0
        ^color -> 1
        _ -> -1
      end

    stones_squares(state, color, i + 1, sum + n)
  end

  defp can_move(state, color), do: can_move_squares(state, color, 0)
  defp can_move_squares(state, _color, i) when i >= tuple_size(elem(state, 2)), do: false

  defp can_move_squares(state, color, i) do
    {at, _, _} = elem(elem(state, 2), i)

    if elem(elem(state, 0), at) == nil and legal(state, at, color),
      do: true,
      else: can_move_squares(state, color, i + 1)
  end

  defp legal(state, at, color), do: legal_dirs(state, at, color, 0)
  defp legal_dirs(_state, _at, _color, 8), do: false

  defp legal_dirs(state, at, color, i) do
    step = step(elem(state, 1), i)
    next = at + step

    if elem(elem(state, 0), next) == other(color) and ray_legal(state, next + step, step, color),
      do: true,
      else: legal_dirs(state, at, color, i + 1)
  end

  defp ray_legal(state, at, step, color) do
    case elem(elem(state, 0), at) do
      ^color -> true
      nil -> false
      _ -> ray_legal(state, at + step, step, color)
    end
  end

  defp play(state, at, color) do
    {board, flips, changed} =
      flip_dirs(elem(state, 0), elem(state, 3), at, color, elem(state, 1), 0, false)

    if not changed,
      do: {false, state},
      else: {true, put_elem(put_elem(state, 0, put_elem(board, at, color)), 3, flips)}
  end

  defp flip_dirs(board, flips, _at, _color, _width, 8, changed), do: {board, flips, changed}

  defp flip_dirs(board, flips, at, color, width, d, changed) do
    step = step(width, d)

    if elem(board, at + step) == other(color) do
      {line, ending} = collect_line(board, at + step, step, color, [])

      if ending do
        {board, flips} = flip_line(board, flips, line, color)
        flip_dirs(board, flips, at, color, width, d + 1, true)
      else
        flip_dirs(board, flips, at, color, width, d + 1, changed)
      end
    else
      flip_dirs(board, flips, at, color, width, d + 1, changed)
    end
  end

  defp collect_line(board, at, step, color, acc) do
    case elem(board, at) do
      ^color -> {acc, true}
      nil -> {acc, false}
      _ -> collect_line(board, at + step, step, color, [at | acc])
    end
  end

  defp flip_line(board, flips, [], _color), do: {board, flips}

  defp flip_line(board, flips, [at | rest], color),
    do: flip_line(put_elem(board, at, color), [at | flips], rest, color)

  defp undo(state, at, color, mark) do
    flips = elem(state, 3)
    {board, rest} = undo_flips(elem(state, 0), flips, mark, other(color))
    put_elem(put_elem(put_elem(state, 0, put_elem(board, at, nil)), 3, rest), 5, elem(state, 5))
  end

  defp undo_flips(board, flips, mark, _color) when length(flips) <= mark, do: {board, flips}

  defp undo_flips(board, flips, mark, color) do
    [at | rest] = flips
    undo_flips(put_elem(board, at, color), rest, mark, color)
  end

  defp other(:black), do: :white
  defp other(:white), do: :black
  defp step(width, 0), do: -width - 1
  defp step(width, 1), do: -width
  defp step(width, 2), do: -width + 1
  defp step(_width, 3), do: -1
  defp step(_width, 4), do: 1
  defp step(width, 5), do: width - 1
  defp step(width, 6), do: width
  defp step(width, 7), do: width + 1
  defp bool(true), do: 1
  defp bool(false), do: 0
end
