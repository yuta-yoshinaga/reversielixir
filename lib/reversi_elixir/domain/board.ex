defmodule ReversiElixir.Domain.Board do
  @moduledoc "Stores Reversi stones, legal moves, and edge information."
  defstruct [:size, :cells, :old, :counts, :moves, :maxima, :stones]
  @dirs List.to_tuple(for y <- -1..1, x <- -1..1, {y, x} != {0, 0}, do: {y, x})
  @doc "Creates a board with its four starting stones."
  def new(n) when n in 6..20 do
    c = div(n, 2)

    cells =
      for y <- 0..(n - 1), x <- 0..(n - 1) do
        cond do
          {y, x} in [{c - 1, c - 1}, {c, c}] -> :black
          {y, x} in [{c - 1, c}, {c, c - 1}] -> :white
          true -> nil
        end
      end

    board = %__MODULE__{size: n, cells: List.to_tuple(cells), old: List.to_tuple(cells)}
    recalculate(board)
  end

  @doc "Returns the stone at a square or nil when it is off the board."
  def at(%__MODULE__{size: n, cells: cells}, {y, x}) when y >= 0 and x >= 0 and y < n and x < n,
    do: elem(cells, y * n + x)

  def at(_, _), do: nil

  @doc "Returns the stone at a square before the latest board change."
  def old_stone(%__MODULE__{size: n, old: old}, {y, x})
      when y >= 0 and x >= 0 and y < n and x < n,
      do: elem(old, y * n + x)

  def old_stone(_, _), do: nil

  @doc "Counts stones of a color."
  def stones(%__MODULE__{stones: stones}, color), do: elem(stones, color_index(color))

  @doc "Lists legal moves in row-major order."
  def legal_moves(%__MODULE__{moves: moves}, color), do: elem(moves, color_index(color))

  @doc "Returns the number of opponent stones a move captures."
  def count(%__MODULE__{size: n, counts: counts}, {y, x}, color)
      when y >= 0 and x >= 0 and y < n and x < n,
      do: elem(elem(counts, color_index(color)), y * n + x)

  def count(_, _, _), do: 0

  @doc "Returns 0 for an illegal square, 1 for a legal move, and 2 for a best move."
  def mark(b, p, color) do
    c = count(b, p, color)

    cond do
      c == 0 -> 0
      c == elem(b.maxima, color_index(color)) -> 2
      true -> 1
    end
  end

  @doc "Places a legal stone and flips captured stones."
  def play(b, {y, x} = p, color) do
    legal? = count(b, p, color) > 0
    flips = if legal?, do: flips(b, p, color), else: []

    if not legal? or y < 0 or x < 0 or y >= b.size or x >= b.size do
      {:error, :illegal}
    else
      cells =
        Enum.reduce([p | flips], b.cells, fn {a, c}, acc ->
          put_elem(acc, a * b.size + c, color)
        end)

      {:ok, recalculate(%{b | cells: cells, old: b.cells})}
    end
  end

  @doc "Replaces one stone without recalculating legal move data."
  def force(b, {y, x}, color) when y >= 0 and x >= 0 and y < b.size and x < b.size,
    do: %{b | cells: put_elem(b.cells, y * b.size + x, color), old: b.cells}

  def force(_, _, _), do: nil

  defp recalculate(b) do
    {black_counts, black_moves, black_max, white_counts, white_moves, white_max, black, white} =
      scan(b.cells, b.size, 0, [], [], 0, [], [], 0, 0, 0)

    %{
      b
      | counts: {black_counts, white_counts},
        moves: {black_moves, white_moves},
        maxima: {black_max, white_max},
        stones: {black, white}
    }
  end

  defp scan(
         _cells,
         size,
         i,
         black_counts,
         black_moves,
         black_max,
         white_counts,
         white_moves,
         white_max,
         black,
         white
       )
       when i == size * size do
    {List.to_tuple(Enum.reverse(black_counts)), Enum.reverse(black_moves), black_max,
     List.to_tuple(Enum.reverse(white_counts)), Enum.reverse(white_moves), white_max, black,
     white}
  end

  defp scan(
         cells,
         size,
         i,
         black_counts,
         black_moves,
         black_max,
         white_counts,
         white_moves,
         white_max,
         black,
         white
       ) do
    y = div(i, size)
    x = rem(i, size)
    b_count = count_at(cells, size, y, x, :black)
    w_count = count_at(cells, size, y, x, :white)
    {black_moves, black_max} = add_move(black_moves, black_max, b_count, y, x)
    {white_moves, white_max} = add_move(white_moves, white_max, w_count, y, x)
    stone = elem(cells, i)

    scan(
      cells,
      size,
      i + 1,
      [b_count | black_counts],
      black_moves,
      black_max,
      [w_count | white_counts],
      white_moves,
      white_max,
      black + if(stone == :black, do: 1, else: 0),
      white + if(stone == :white, do: 1, else: 0)
    )
  end

  defp add_move(moves, maximum, count, y, x) do
    if count > 0, do: {[{y, x} | moves], max(maximum, count)}, else: {moves, maximum}
  end

  defp count_at(cells, size, y, x, color) do
    if elem(cells, y * size + x) != nil do
      0
    else
      count_dirs(cells, size, y, x, color, 0, 0)
    end
  end

  defp count_dirs(_cells, _size, _y, _x, _color, 8, total), do: total

  defp count_dirs(cells, size, y, x, color, i, total) do
    {dy, dx} = elem(@dirs, i)
    count = ray_count(cells, size, y + dy, x + dx, dy, dx, color, 0)
    count_dirs(cells, size, y, x, color, i + 1, total + count)
  end

  defp ray_count(cells, size, y, x, dy, dx, color, n)
       when y >= 0 and x >= 0 and y < size and x < size do
    case elem(cells, y * size + x) do
      other when not is_nil(other) and other != color ->
        ray_count(cells, size, y + dy, x + dx, dy, dx, color, n + 1)

      ^color when n > 0 ->
        n

      _ ->
        0
    end
  end

  defp ray_count(_, _, _, _, _, _, _, _), do: 0

  defp color_index(:black), do: 0
  defp color_index(:white), do: 1

  defp flips(b, {y, x}, color) do
    if y < 0 or x < 0 or y >= b.size or x >= b.size or at(b, {y, x}) != nil,
      do: [],
      else:
        Enum.flat_map(Tuple.to_list(@dirs), fn {dy, dx} ->
          ray(b, y + dy, x + dx, dy, dx, color, [])
        end)
  end

  defp ray(b, y, x, dy, dx, color, acc) when y >= 0 and x >= 0 and y < b.size and x < b.size do
    case at(b, {y, x}) do
      other when other != nil and other != color ->
        ray(b, y + dy, x + dx, dy, dx, color, [{y, x} | acc])

      ^color when acc != [] ->
        acc

      _ ->
        []
    end
  end

  defp ray(_, _, _, _, _, _, _), do: []

  @doc "Returns the square's corner edge tier, or nil away from an edge."
  def edge_tier(%__MODULE__{size: n}, {y, x}) when y < n and x < n do
    cond do
      y in [0, n - 1] and x in [0, n - 1] ->
        0

      (y in [0, n - 1] and x in [1, n - 2]) or (x in [0, n - 1] and y in [1, n - 2]) or
          (y in [1, n - 2] and x in [1, n - 2]) ->
        1

      (y in [0, n - 1] and x in [2, n - 3]) or (x in [0, n - 1] and y in [2, n - 3]) or
          (y in [2, n - 3] and x in [2, n - 3]) ->
        2

      (y in [0, n - 1] and x in 3..(n - 4)) or (x in [0, n - 1] and y in 3..(n - 4)) ->
        3

      true ->
        nil
    end
  end

  def edge_tier(_, _), do: nil
  @doc "Reports whether the square is connected to a corner by safe stones."
  def check_edge(%__MODULE__{size: n} = b, color, {y, x}) when y < n and x < n do
    cases = [
      {y == 0 and x == 1, 0, 1},
      {y == 1 and x == 0, 1, 0},
      {y == 1 and x == 1, 1, 1},
      {y == 0 and x == n - 2, 0, -1},
      {y == 1 and x == n - 1, 1, 0},
      {y == 1 and x == n - 2, 1, -1},
      {y == n - 2 and x == 0, -1, 0},
      {y == n - 1 and x == 1, 0, 1},
      {y == n - 2 and x == 1, -1, 1},
      {y == n - 2 and x == n - 1, -1, 0},
      {y == n - 1 and x == n - 2, 0, -1},
      {y == n - 2 and x == n - 2, -1, -1}
    ]

    Enum.any?(cases, fn {matches, dy, dx} ->
      matches and edge_line?(b, color, y, x, dy, dx, false, false)
    end)
  end

  def check_edge(_, _, _), do: false

  defp edge_line?(b, color, y, x, dy, dx, own?, opponent?) do
    if y < 0 or x < 0 or y >= b.size or x >= b.size do
      own? and not opponent?
    else
      case at(b, {y, x}) do
        ^color ->
          edge_line?(b, color, y + dy, x + dx, dy, dx, true, opponent?)

        nil when own? ->
          not opponent?

        other when not is_nil(other) and own? ->
          edge_line?(b, color, y + dy, x + dx, dy, dx, own?, true)

        _ ->
          edge_line?(b, color, y + dy, x + dx, dy, dx, own?, opponent?)
      end
    end
  end
end
