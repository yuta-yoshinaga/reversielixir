defmodule ReversiElixir.Application do
  @moduledoc false
  use Application
  @impl true
  def start(_type, _args) do
    if Application.get_env(:reversielixir, :server, false) do
      port = parse_port(System.get_env("PORT", "80"))
      picker = &(:rand.uniform(&1) - 1)
      sessions = Supervisor.child_spec({ReversiElixir.Web.Sessions, []}, id: :sessions)

      bandit = %{
        id: :bandit,
        start: {__MODULE__, :start_bandit, [port, picker]},
        type: :supervisor,
        restart: :permanent,
        shutdown: :infinity
      }

      Supervisor.start_link([sessions, bandit],
        strategy: :one_for_one,
        name: ReversiElixir.Supervisor
      )
    else
      Supervisor.start_link([], strategy: :one_for_one, name: ReversiElixir.Supervisor)
    end
  end

  def start_bandit(supervisor, port, picker) do
    sessions =
      Supervisor.which_children(supervisor)
      |> Enum.find_value(fn
        {:sessions, pid, _type, _modules} -> pid
        _ -> nil
      end)

    Bandit.start_link(
      plug:
        {ReversiElixir.Web.Router,
         [sessions: sessions, picker: picker, public_dir: Path.join(File.cwd!(), "public")]},
      port: port,
      thousand_island_options: [read_timeout: 30_000, shutdown_timeout: 8_000]
    )
  end

  defp parse_port(value) do
    case Integer.parse(value) do
      {port, ""} when port in 1..65_535 -> port
      _ -> raise ArgumentError, "PORT must be an integer from 1 through 65535"
    end
  end
end
