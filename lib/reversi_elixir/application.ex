defmodule ReversiElixir.Application do
  @moduledoc "Starts the application and optional HTTP server."
  use Application

  @impl true
  @doc "Starts the supervisor and, when configured, Bandit."
  def start(_type, _args) do
    if Application.get_env(:reversielixir, :server, false) do
      port = parse_port(System.get_env("PORT", "80"))
      picker = &(:rand.uniform(&1) - 1)
      sessions_name = ReversiElixir.Web.Sessions
      sessions_opts = [name: sessions_name]

      children = [
        {ReversiElixir.Web.Sessions, sessions_opts},
        {
          Bandit,
          # Bandit compresses by default; reversigo does not, and the proxy in front can.
          plug:
            {ReversiElixir.Web.Router,
             [
               sessions: sessions_name,
               picker: picker,
               public_dir: Path.join(File.cwd!(), "public")
             ]},
          port: port,
          http_options: [compress: false],
          thousand_island_options: [read_timeout: 30_000, shutdown_timeout: 8_000]
        }
      ]

      Supervisor.start_link(children, strategy: :one_for_one, name: ReversiElixir.Supervisor)
    else
      Supervisor.start_link([], strategy: :one_for_one, name: ReversiElixir.Supervisor)
    end
  end

  defp parse_port(value) do
    case Integer.parse(value) do
      {port, ""} when port in 1..65_535 -> port
      _ -> raise ArgumentError, "PORT must be an integer from 1 through 65535"
    end
  end
end
