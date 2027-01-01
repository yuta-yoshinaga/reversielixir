defmodule ReversiElixir.Domain.Search do
  import Bitwise
  @moduledoc "Budgeted alpha-beta search for CPU moves."
  @budget 300_000
  @infinity 1 <<< 30
  @stone_value 100_000

  @doc "Returns the shrinking budget for a CPU reply."
  def cpu_budget(n), do: Bitwise.bsr(@budget, min(n, 62))

  @doc "Applies the fairly strong level's board size cap."
  def level_budget(3, n, b), do: min(b, 100 * n * n)
  def level_budget(_, _, b), do: b

  @doc false
  def estimate(board, color) do
    size = board.size
    width = size + 2
    cells = copy_cells(board.cells, :erlang.make_tuple(width * width, nil), size, width, 0)
    squares = make_squares(size, width, 0, []) |> Enum.sort_by(fn {_, v, _} -> -v end)

    {score, _state} =
      estimate_state({cells, width, List.to_tuple(squares), @budget}, color)

    score
  end

  @doc "Returns indexes of legal moves tied for the best completed search."
  def best_moves(board, color, budget) do
    size = board.size
    width = size + 2
    padded = :erlang.make_tuple(width * width, nil)
    padded = copy_cells(board.cells, padded, size, width, 0)
    squares = make_squares(size, width, 0, []) |> Enum.sort_by(fn {_, v, _} -> -v end)
    square_tuple = List.to_tuple(squares)
    moves = legal_board_squares(padded, width, size, color, 0, [])
    state = {padded, width, square_tuple, budget}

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

  defp legal_board_squares(_cells, _width, size, _color, i, acc) when i >= size * size,
    do: Enum.reverse(acc)

  defp legal_board_squares(cells, width, size, color, i, acc) do
    at = (div(i, size) + 1) * width + rem(i, size) + 1

    acc =
      if elem(cells, at) == nil and legal_cells(cells, width, at, color),
        do: [at | acc],
        else: acc

    legal_board_squares(cells, width, size, color, i + 1, acc)
  end

  defp legal_cells(cells, width, at, color), do: legal_dirs({cells, width}, at, color, 0)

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
    next_best = if elem(state, 3) < 0 and depth > 0, do: best, else: equal

    if elem(state, 3) < 0,
      do: {next_best, state},
      else: best_depth(state, moves, color, depth + 1, empty, next_best, order)
  end

  defp root_moves(state, _moves, _color, _depth, _i, value, equal, []),
    do: {Enum.reverse(equal), state, value}

  defp root_moves(state, moves, color, depth, i, value, equal, [index | order]) do
    at = Enum.at(moves, index)
    original = elem(state, 0)
    {played, state} = play(state, at, color)

    {score0, state} =
      if played,
        do: search(state, other(color), depth, -@infinity, -(value - 1)),
        else: {0, state}

    state = if played, do: restore(state, original), else: state
    score = -score0

    if elem(state, 3) < 0 and depth > 0 do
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

  defp search(state, color, 0, _alpha, _beta), do: estimate_state(state, color)

  defp search(state, color, depth, alpha, beta) do
    state = spend(state)

    if elem(state, 3) < 0,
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
    original = elem(state, 0)
    empty = elem(original, at) == nil
    {played, state} = if empty, do: play(state, at, color), else: {false, state}

    if not played do
      search_squares(state, color, depth, alpha, beta, i + 1, value, moved)
    else
      {child, state} = search(state, other(color), depth - 1, -beta, -alpha)
      state = restore(state, original)

      if elem(state, 3) < 0 do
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
    budget = elem(state, 3) - tuple_size(elem(state, 2))
    put_elem(state, 3, budget)
  end

  defp estimate_state(state, color) do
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
    {board, changed} = flip_dirs(elem(state, 0), at, color, elem(state, 1), 0, false)

    if changed,
      do: {true, put_elem(state, 0, put_elem(board, at, color))},
      else: {false, state}
  end

  defp restore(state, cells), do: put_elem(state, 0, cells)

  defp flip_dirs(board, _at, _color, _width, 8, changed), do: {board, changed}

  defp flip_dirs(board, at, color, width, d, changed) do
    step = step(width, d)
    next = at + step

    if elem(board, next) == other(color) do
      count = line_count(board, next, step, color, 0)

      if count > 0 do
        board = flip_line(board, next, step, count, color)
        flip_dirs(board, at, color, width, d + 1, true)
      else
        flip_dirs(board, at, color, width, d + 1, changed)
      end
    else
      flip_dirs(board, at, color, width, d + 1, changed)
    end
  end

  defp line_count(board, at, step, color, count) do
    case elem(board, at) do
      ^color when count > 0 -> count
      ^color -> 0
      nil -> 0
      _ -> line_count(board, at + step, step, color, count + 1)
    end
  end

  defp flip_line(board, _at, _step, 0, _color), do: board

  defp flip_line(board, at, step, count, color),
    do: flip_line(put_elem(board, at, color), at + step, step, count - 1, color)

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
