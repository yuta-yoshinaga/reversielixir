defmodule ReversiElixir.Web.GameServer do
  @moduledoc false
  use GenServer
  alias ReversiElixir.Adapter.Controller

  def start_link({sessions, picker, game}),
    do: GenServer.start_link(__MODULE__, {sessions, picker, game})

  def run(pid, form, lost?), do: GenServer.call(pid, {:run, form, lost?}, :infinity)

  def init({sessions, picker, game}),
    do: {:ok, %{monitor: Process.monitor(sessions), picker: picker, game: game}}

  def handle_call({:run, form, lost?}, _from, state) do
    {status, body, game} = Controller.execute(form, state.game, lost?)
    {:reply, {{status, body}, not game.ended, game}, %{state | game: game}}
  end

  def handle_info({:DOWN, monitor, :process, _pid, _reason}, %{monitor: monitor} = state),
    do: {:stop, :normal, state}
end
