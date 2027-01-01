defmodule ReversiElixir.Domain.Board do
  @moduledoc false
  defstruct [:size, :cells, :old]
  @dirs for y <- -1..1, x <- -1..1, {y, x} != {0, 0}, do: {y, x}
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

    %__MODULE__{size: n, cells: List.to_tuple(cells), old: List.to_tuple(cells)}
  end

  def at(%__MODULE__{size: n, cells: cells}, {y, x}) when y >= 0 and x >= 0 and y < n and x < n,
    do: elem(cells, y * n + x)

  def at(_, _), do: nil

  def stones(%__MODULE__{cells: cells}, color),
    do: cells |> Tuple.to_list() |> Enum.count(&(&1 == color))

  def legal_moves(b, color),
    do: for(y <- 0..(b.size - 1), x <- 0..(b.size - 1), count(b, {y, x}, color) > 0, do: {y, x})

  def count(b, p, color), do: flips(b, p, color) |> length()

  def mark(b, p, color) do
    c = count(b, p, color)

    if c == 0,
      do: 0,
      else:
        if(c == Enum.max([0 | Enum.map(legal_moves(b, color), &count(b, &1, color))]),
          do: 2,
          else: 1
        )
  end

  def play(b, {y, x} = p, color) do
    flips = flips(b, p, color)

    if flips == [] or y < 0 or x < 0 or y >= b.size or x >= b.size do
      {:error, :illegal}
    else
      cells =
        Enum.reduce([p | flips], b.cells, fn {a, c}, acc ->
          put_elem(acc, a * b.size + c, color)
        end)

      {:ok, %{b | cells: cells, old: b.cells}}
    end
  end

  def force(b, {y, x}, color) when y >= 0 and x >= 0 and y < b.size and x < b.size,
    do: %{b | cells: put_elem(b.cells, y * b.size + x, color), old: b.cells}

  def force(_, _, _), do: nil

  defp flips(b, {y, x}, color) do
    if y < 0 or x < 0 or y >= b.size or x >= b.size or at(b, {y, x}) != nil,
      do: [],
      else: Enum.flat_map(@dirs, fn {dy, dx} -> ray(b, y + dy, x + dx, dy, dx, color, []) end)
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
  def check_edge(_b, _color, _point), do: false
end
