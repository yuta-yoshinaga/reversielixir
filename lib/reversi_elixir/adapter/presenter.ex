defmodule ReversiElixir.Adapter.Presenter do
  @moduledoc "Serializes game events in the page callback format."
  @doc "Serializes events as a successful response."
  def output(events), do: response("[SUCCESS]", Enum.map(events, &format/1))
  @doc "Returns the empty response used for unknown commands."
  def output_unknown, do: response("", [])

  defp response(auth, funcs),
    do:
      "{\"Auth\":" <>
        JSON.encode!(auth) <> ",\"Callbacks\":{\"Funcs\":[" <> Enum.join(funcs, ",") <> "]}}"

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

    vals =
      [name | Enum.map(params, &to_string/1)]
      |> Enum.take(6)
      |> Kernel.++(List.duplicate("", max(0, 6 - length([name | params]))))

    params = Enum.with_index(["Param1", "Param2", "Param3", "Param4", "Param5"], 1)

    body =
      Enum.map_join(params, "", fn {key, i} ->
        ",\"#{key}\":" <> JSON.encode!(Enum.at(vals, i))
      end)

    "{\"Function\":" <> JSON.encode!(Enum.at(vals, 0)) <> body <> "}"
  end

  defp color(:black), do: 1
  defp color(:white), do: 2
  defp color(_), do: 0
end
