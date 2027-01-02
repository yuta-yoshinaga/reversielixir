defmodule ReversiElixir.Adapter.Controller do
  @moduledoc "Routes web form commands to game operations and presenter."
  alias ReversiElixir.UseCase.Interactor
  alias ReversiElixir.Adapter.Presenter
  alias ReversiElixir.Adapter.SettingParser

  @doc "Executes a form command and returns status, response body, and game."
  def execute(form, game, lost?) do
    command = Map.get(form, "func", "")

    cond do
      lost? and command in ["reset", "redraw", "reversiPlay", "undo"] ->
        {:conflict, Presenter.output_unknown(), game}

      command in ["setSetting", "resume"] ->
        setting_command(command, Map.get(form, "para"), game)

      command == "reset" ->
        game |> Interactor.reset(&Presenter.output/1) |> result(game)

      command == "redraw" ->
        game |> Interactor.redraw(&Presenter.output/1) |> result(game)

      command == "reversiPlay" ->
        y = atoi(Map.get(form, "y"))
        x = atoi(Map.get(form, "x"))
        game |> Interactor.play(y, x, &Presenter.output/1) |> result(game)

      command == "undo" ->
        game |> Interactor.undo(&Presenter.output/1) |> result(game)

      true ->
        {:ok, Presenter.output_unknown(), game}
    end
  end

  defp setting_command(command, para, game) when is_binary(para) do
    case SettingParser.parse(para) do
      {:ok, s} ->
        case command do
          "setSetting" -> Interactor.set_setting(game, s, &Presenter.output/1)
          "resume" -> Interactor.resume(game, s, &Presenter.output/1)
        end
        |> result(game)

      _ ->
        {:bad_request, Presenter.output_unknown(), game}
    end
  end

  defp setting_command(_, _, game), do: {:bad_request, Presenter.output_unknown(), game}

  defp result({:ok, output, game}, _old), do: {:ok, output, game}

  defp result({:error, :invalid_setting}, game),
    do: {:bad_request, Presenter.output_unknown(), game}

  defp atoi(nil), do: 0

  defp atoi(s) when is_binary(s) do
    case Integer.parse(s, 10) do
      {n, ""} -> min(max(n, -9_223_372_036_854_775_808), 9_223_372_036_854_775_807)
      _ -> 0
    end
  end
end
