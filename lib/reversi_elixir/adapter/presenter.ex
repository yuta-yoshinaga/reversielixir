defmodule ReversiElixir.Adapter.Presenter do
  @moduledoc "Serializes game events in the page callback format."
  @doc "Serializes events as a successful response."
  def output(events), do: response("[SUCCESS]", events)
  @doc "Returns the empty response used for unknown commands."
  def output_unknown, do: response("", [])

  defp response(auth, funcs) do
    body = funcs |> Enum.map(&format/1) |> Enum.intersperse(",")

    IO.iodata_to_binary([
      "{\"Auth\":",
      JSON.encode!(auth),
      ",\"Callbacks\":{\"Funcs\":[",
      body,
      "]}}"
    ])
  end

  defp format(event) do
    {name, params} =
      case event do
        {:draw, {y, x}, stone, mark, count} -> {"DrawSingle", [y, x, color(stone), mark, count]}
        {:col, s} -> {"CurColMsg", [s]}
        {:score, s} -> {"CurStsMsg", [s]}
        {:dialog, t, s} -> {"ViewMsgDlg", [t, s]}
        {:wait, n} -> {"Wait", [n]}
        {:last, nil} -> {"LastMove", [-1, -1]}
        {:last, {y, x}} -> {"LastMove", [y, x]}
        {:moves, s, undo} -> {"Moves", [s, if(undo, do: "1", else: "")]}
        {:result, w, p, l} -> {"GameResult", [color(w), color(p), if(l == nil, do: 0, else: l)]}
      end

    vals = [name | params]
    [function | values] = Enum.take(vals ++ List.duplicate("", 6), 6)
    ["{\"Function\":", JSON.encode!(function), params_iodata(values), "}"]
  end

  defp params_iodata([a, b, c, d, e]),
    do: [
      ",\"Param1\":",
      value(a),
      ",\"Param2\":",
      value(b),
      ",\"Param3\":",
      value(c),
      ",\"Param4\":",
      value(d),
      ",\"Param5\":",
      value(e)
    ]

  defp value(n) when is_integer(n), do: JSON.encode!(Integer.to_string(n))
  defp value(v), do: JSON.encode!(v)

  defp color(:black), do: 1
  defp color(:white), do: 2
  defp color(_), do: 0
end
