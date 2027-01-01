defmodule ReversiElixir.Web.GameServer do
  @moduledoc "Serializes commands for one stored game."
  use GenServer
  alias ReversiElixir.Adapter.Controller
  alias ReversiElixir.Web.GameCookie

  @doc "Starts a game process that ends with its sessions process. It is not linked, so a crash stays its own."
  def start({sessions, game}), do: GenServer.start(__MODULE__, {sessions, game})

  @doc "Executes a command and returns its response and cookie value."
  def run(pid, form, lost?), do: GenServer.call(pid, {:run, form, lost?}, :infinity)

  @impl true
  @doc "Initializes the monitored game state."
  def init({sessions, game}),
    do: {:ok, %{monitor: Process.monitor(sessions), game: game}}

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
