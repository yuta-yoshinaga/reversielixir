defmodule ReversiElixir.Web.GameServer do
  @moduledoc "Serializes commands for one stored game."
  use GenServer
  alias ReversiElixir.Adapter.Controller
  alias ReversiElixir.Web.GameCookie

  @doc "Starts a game process monitored by its sessions process."
  def start_link({sessions, picker, game}),
    do: GenServer.start_link(__MODULE__, {sessions, picker, game})

  @doc "Executes a command and returns its response and cookie value."
  def run(pid, form, lost?), do: GenServer.call(pid, {:run, form, lost?}, :infinity)

  @impl true
  @doc "Initializes the monitored game state."
  def init({sessions, picker, game}),
    do: {:ok, %{monitor: Process.monitor(sessions), picker: picker, game: game}}

  @impl true
  @doc "Runs a command against the stored game."
  def handle_call({:run, form, lost?}, _from, state) do
    {status, body, game} = Controller.execute(form, state.game, lost?)
    cookie = if game.ended, do: nil, else: GameCookie.encode(game)
    {:reply, {status, body, cookie}, %{state | game: game}}
  end

  @impl true
  @doc "Stops when the sessions process exits."
  def handle_info({:DOWN, monitor, :process, _pid, _reason}, %{monitor: monitor} = state),
    do: {:stop, :normal, state}
end
