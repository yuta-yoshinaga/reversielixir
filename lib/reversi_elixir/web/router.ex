defmodule ReversiElixir.Web.Router do
  @moduledoc "Routes HTTP requests to the game controller and static assets."
  @behaviour Plug
  require Logger
  alias ReversiElixir.Domain.Game
  alias ReversiElixir.Adapter.Controller
  alias ReversiElixir.Web.{Assets, GameCookie, GameServer, Sessions}

  @session "cookie-name"
  @game "reversi-game"
  @max_age 2_592_000

  @impl true
  @doc "Loads static assets and normalizes router options."
  def init(opts) do
    {:ok, assets} = Assets.load(Keyword.fetch!(opts, :public_dir))
    Map.new(opts) |> Map.put(:assets, assets)
  end

  @impl true
  @doc "Dispatches one Plug connection."
  def call(conn, opts) do
    conn = secure_headers(conn)

    try do
      dispatch(conn, opts)
    rescue
      error ->
        Logger.error("web request failed: #{Exception.format(:error, error, __STACKTRACE__)}")
        Plug.Conn.send_resp(conn, 500, "")
    catch
      kind, reason ->
        Logger.error("web request failed: #{inspect({kind, reason})}")
        Plug.Conn.send_resp(conn, 500, "")
    end
  end

  defp dispatch(%Plug.Conn{method: "POST", request_path: "/FrontController"} = conn, opts) do
    if same_site?(conn),
      do: handle_controller(conn, opts),
      else: Plug.Conn.send_resp(conn, 403, "")
  end

  defp dispatch(%Plug.Conn{method: "GET", request_path: "/version"} = conn, _opts) do
    value = System.get_env("RENDER_GIT_COMMIT", "unknown") <> "\n"

    conn
    |> Plug.Conn.put_resp_header("content-type", "text/plain; charset=utf-8")
    |> Plug.Conn.put_resp_header("cache-control", "no-store")
    |> Plug.Conn.send_resp(200, value)
  end

  defp dispatch(conn, opts), do: Assets.serve(conn, opts.assets)

  defp handle_controller(conn, opts) do
    case consume_body(conn) do
      {:timeout, conn} -> Plug.Conn.send_resp(conn, 408, "")
      {body, conn} -> execute_request(conn, opts, parse_form(body), read_cookies(conn))
    end
  end

  defp execute_request(conn, opts, form, cookies) do
    sid = Map.get(cookies, @session)
    saved = Map.get(cookies, @game)
    found = if sid, do: Sessions.find(opts.sessions, sid), else: :error

    result =
      case found do
        {:ok, pid} ->
          case run_stored(pid, form, false) do
            {:ok, status, body, cookie} -> {:stored, status, body, cookie, sid}
            :missing -> run_new(opts, form, sid, saved)
            :failure -> :failure
          end

        :error ->
          run_new(opts, form, sid, saved)
      end

    respond(conn, opts, result)
  end

  defp run_stored(pid, form, lost?) do
    try do
      {status, body, cookie} = GameServer.run(pid, form, lost?)
      {:ok, status, body, cookie}
    catch
      :exit, reason when reason in [:noproc, :normal, :shutdown] ->
        :missing

      :exit, {reason, {GenServer, :call, _args}} when reason in [:noproc, :normal, :shutdown] ->
        :missing

      :exit, reason ->
        Logger.error("game process failed: #{inspect(reason)}")
        :failure
    end
  end

  defp run_new(opts, form, sid, saved) do
    restored = if saved, do: GameCookie.decode(saved, opts.picker), else: :error
    lost? = not is_nil(sid) and match?(:error, restored)

    game =
      case restored do
        {:ok, value} -> value
        :error -> Game.new(opts.picker)
      end

    {status, body, game} = Controller.execute(form, game, lost?)

    if status == :conflict do
      {:response, status, body}
    else
      {id, _pid} = Sessions.create(opts.sessions, game)
      cookie = if game.ended, do: nil, else: GameCookie.encode(game)
      {:new, status, body, cookie, id}
    end
  end

  defp respond(conn, _opts, :failure), do: Plug.Conn.send_resp(conn, 500, "")

  defp respond(conn, _opts, {:response, status, body}) do
    conn
    |> Plug.Conn.put_resp_header("content-type", "application/json")
    |> Plug.Conn.send_resp(http_status(status), body)
  end

  defp respond(conn, opts, {:stored, status, body, cookie, id}) do
    :ok = Sessions.touch(opts.sessions, id)

    send_game_response(
      conn,
      status,
      body,
      id,
      if(opts_game_ended?(cookie), do: nil, else: cookie)
    )
  end

  defp respond(conn, _opts, {:new, status, body, cookie, id}),
    do: send_game_response(conn, status, body, id, cookie)

  defp opts_game_ended?(cookie), do: is_nil(cookie)

  defp send_game_response(conn, status, body, id, cookie) do
    secure =
      conn.scheme == :https or Plug.Conn.get_req_header(conn, "x-forwarded-proto") == ["https"]

    secure_attr = if secure, do: "; Secure", else: ""
    game_value = cookie || ""
    game_age = if cookie, do: @max_age, else: 0

    conn
    |> Plug.Conn.prepend_resp_headers([
      {"set-cookie",
       "#{@session}=#{id}; Path=/; Max-Age=#{@max_age}; HttpOnly#{secure_attr}; SameSite=Lax"},
      {"set-cookie",
       "#{@game}=#{game_value}; Path=/FrontController; Max-Age=#{game_age}; HttpOnly#{secure_attr}; SameSite=Lax"}
    ])
    |> Plug.Conn.put_resp_header("content-type", "application/json")
    |> Plug.Conn.send_resp(http_status(status), body)
  end

  defp http_status(:bad_request), do: 400
  defp http_status(:conflict), do: 409
  defp http_status(_), do: 200

  defp consume_body(conn) do
    case Plug.Conn.read_body(conn, length: 1_048_576, read_length: 65_536, read_timeout: 30_000) do
      {:ok, body, conn} -> {body, conn}
      {:more, _body, conn} -> {"", conn}
      {:error, :timeout} -> {:timeout, conn}
      {:error, _} -> {"", conn}
    end
  end

  defp parse_form(body) do
    body
    |> URI.query_decoder(:www_form)
    |> Enum.reduce(%{}, fn {key, val}, acc -> Map.put_new(acc, key, val) end)
  rescue
    _ -> %{}
  end

  defp read_cookies(conn) do
    conn
    |> Plug.Conn.get_req_header("cookie")
    |> Enum.flat_map(&String.split(&1, ";"))
    |> Enum.reduce(%{}, fn part, acc ->
      case String.split(String.trim(part), "=", parts: 2) do
        [key, value] -> Map.put_new(acc, key, value)
        _ -> acc
      end
    end)
  end

  defp same_site?(conn) do
    case Plug.Conn.get_req_header(conn, "sec-fetch-site") do
      [site | _] ->
        site in ["same-origin", "none"]

      [] ->
        host_header = Plug.Conn.get_req_header(conn, "host")
        host_header = if host_header == [], do: [conn.host], else: host_header

        case {Plug.Conn.get_req_header(conn, "origin"), host_header} do
          {[], _} ->
            true

          {[origin | _], [host | _]} ->
            case String.split(origin, "://", parts: 2) do
              [_scheme, rest] ->
                authority = rest |> String.split("/", parts: 2) |> hd()

                host_with_port = "#{host}:#{conn.port}"
                normalized_authority = String.downcase(authority)

                normalized_authority in [String.downcase(host), String.downcase(host_with_port)]

              _ ->
                false
            end

          _ ->
            false
        end
    end
  end

  defp secure_headers(conn) do
    Plug.Conn.register_before_send(conn, fn response ->
      response
      |> Plug.Conn.put_resp_header("x-content-type-options", "nosniff")
      |> Plug.Conn.put_resp_header("referrer-policy", "same-origin")
    end)
  end
end
