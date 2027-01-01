defmodule ReversiElixir.Adapter.Controller do
  @moduledoc "Routes web form commands to the game and presenter."
  alias ReversiElixir.Domain.{Game, Setting}
  alias ReversiElixir.Adapter.Presenter

  @doc "Executes a form command and returns status, response body, and game."
  def execute(form, game, lost?) do
    command = Map.get(form, "func", "")

    cond do
      lost? and command in ["reset", "redraw", "reversiPlay", "undo"] ->
        {:conflict, Presenter.output_unknown(), game}

      command in ["setSetting", "resume"] ->
        setting_command(command, Map.get(form, "para"), game)

      command == "reset" ->
        result(Game.reset(game))

      command == "redraw" ->
        result(Game.redraw(game))

      command == "reversiPlay" ->
        result(Game.play(game, atoi(Map.get(form, "y")), atoi(Map.get(form, "x"))))

      command == "undo" ->
        result(Game.undo(game))

      true ->
        {:ok, Presenter.output_unknown(), game}
    end
  end

  defp setting_command(command, para, game) when is_binary(para) do
    case Setting.from_json(para) do
      {:ok, s} ->
        case if(command == "setSetting", do: :start, else: :continue) do
          :start ->
            start_result(game, s)

          :continue ->
            case Game.continue_with(game, s) do
              {:ok, g} -> result(g)
              :error -> start_result(game, s)
            end
        end

      _ ->
        {:bad_request, Presenter.output_unknown(), game}
    end
  end

  defp setting_command(_, _, game), do: {:bad_request, Presenter.output_unknown(), game}

  defp result(g) do
    {events, g} = Game.take_events(g)
    {:ok, Presenter.output(events), g}
  end

  defp start_result(game, s) do
    case Game.start(game, s) do
      {:ok, g} -> result(g)
      _ -> {:bad_request, Presenter.output_unknown(), game}
    end
  end

  defp atoi(nil), do: 0

  defp atoi(s) when is_binary(s) do
    case Integer.parse(s, 10) do
      {n, ""} -> min(max(n, -9_223_372_036_854_775_808), 9_223_372_036_854_775_807)
      _ -> 0
    end
  end
end
