defmodule ReversiElixir.Web.Router do
  @moduledoc false
  use Plug.Router
  alias ReversiElixir.Domain.Game
  alias ReversiElixir.Web.{Assets, GameCookie, GameServer, Sessions}
  @session "cookie-name"
  @game "reversi-game"
  @max_age 2_592_000

  def call(conn, opts),
    do: super(conn |> Plug.Conn.assign(:router_opts, opts) |> secure_headers(), opts)

  def init(opts) do
    {:ok, assets} = Assets.load(Keyword.fetch!(opts, :public_dir))
    Map.new(opts) |> Map.put(:assets, assets)
  end

  plug :match
  plug :dispatch

  post "/FrontController" do
    if same_site?(conn) do
      handle_controller(conn, conn.assigns.router_opts)
    else
      Plug.Conn.send_resp(conn, 403, "")
    end
  end

  get "/version" do
    value = System.get_env("RENDER_GIT_COMMIT", "unknown") <> "\n"

    conn
    |> Plug.Conn.put_resp_header("content-type", "text/plain; charset=utf-8")
    |> Plug.Conn.put_resp_header("cache-control", "no-store")
    |> Plug.Conn.send_resp(200, value)
  end

  match _ do
    conn |> Assets.serve(conn.assigns.router_opts.assets)
  end

  defp handle_controller(conn, opts) do
    case consume_body(conn) do
      {:timeout, conn} ->
        conn |> Plug.Conn.send_resp(408, "")

      {body, conn} ->
        form = parse_form(body)
        cookies = read_cookies(conn)
        sid = Map.get(cookies, @session)
        saved = Map.get(cookies, @game)
        picker = opts.picker
        found = if sid, do: Sessions.find(opts.sessions, sid), else: :error

        {pid, id, created?} =
          case found do
            {:ok, pid} ->
              {pid, sid, false}

            :error ->
              game =
                case saved && GameCookie.decode(saved, picker) do
                  {:ok, g} -> g
                  _ -> Game.new(picker)
                end

              {id, pid} = Sessions.create(opts.sessions, game)
              {pid, id, true}
          end

        lost? = sid != nil and found == :error and is_nil(saved)

        result =
          try do
            GameServer.run(pid, form, lost?)
          catch
            :exit, _ -> :gone
          end

        case result do
          :gone ->
            retry_missing(conn, opts, form, saved, sid)

          {{:conflict, body}, _live, _game} ->
            if created?, do: GenServer.stop(pid, :normal)

            conn
            |> Plug.Conn.put_resp_header("content-type", "application/json")
            |> Plug.Conn.send_resp(409, body)

          {{status, body}, live?, game} ->
            if not live? and created?, do: GenServer.stop(pid, :normal)
            if live?, do: Sessions.touch(opts.sessions, id), else: :ok
            game_cookie = if live?, do: GameCookie.encode(game), else: ""
            max_age = if live?, do: @max_age, else: 0

            secure_cookie =
              if conn.scheme == :https or
                   Plug.Conn.get_req_header(conn, "x-forwarded-proto") == ["https"],
                 do: "; Secure",
                 else: ""

            headers = [
              {"set-cookie",
               "#{@session}=#{id}; Path=/; Max-Age=#{@max_age}; HttpOnly#{secure_cookie}; SameSite=Lax"},
              {"set-cookie",
               "#{@game}=#{game_cookie}; Path=/FrontController; Max-Age=#{max_age}; HttpOnly#{secure_cookie}; SameSite=Lax"}
            ]

            conn
            |> Plug.Conn.prepend_resp_headers(headers)
            |> Plug.Conn.put_resp_header("content-type", "application/json")
            |> Plug.Conn.send_resp(if(status == :bad_request, do: 400, else: 200), body)
        end
    end
  rescue
    _ -> conn |> Plug.Conn.send_resp(500, "")
  end

  defp retry_missing(conn, opts, form, saved, sid) do
    picker = opts.picker

    game =
      case saved && GameCookie.decode(saved, picker) do
        {:ok, g} -> g
        _ -> Game.new(picker)
      end

    {id, pid} = Sessions.create(opts.sessions, game)

    case GameServer.run(pid, form, sid != nil and is_nil(saved)) do
      {{:conflict, body}, _, _game} ->
        GenServer.stop(pid, :normal)

        conn
        |> Plug.Conn.put_resp_header("content-type", "application/json")
        |> Plug.Conn.send_resp(409, body)

      {{status, body}, live?, game} ->
        cookie = if live?, do: GameCookie.encode(game), else: ""
        age = if live?, do: @max_age, else: 0

        conn
        |> Plug.Conn.prepend_resp_headers([
          {"set-cookie",
           "#{@session}=#{id}; Path=/; Max-Age=#{@max_age}; HttpOnly; SameSite=Lax"},
          {"set-cookie",
           "#{@game}=#{cookie}; Path=/FrontController; Max-Age=#{age}; HttpOnly; SameSite=Lax"}
        ])
        |> Plug.Conn.put_resp_header("content-type", "application/json")
        |> Plug.Conn.send_resp(if(status == :bad_request, do: 400, else: 200), body)
    end
  end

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
        case {Plug.Conn.get_req_header(conn, "origin"), Plug.Conn.get_req_header(conn, "host")} do
          {[], _} ->
            true

          {[origin | _], [host | _]} ->
            case URI.parse(origin) do
              %URI{host: h, port: p} when is_binary(h) ->
                String.downcase(h <> if(p, do: ":#{p}", else: "")) == String.downcase(host)

              _ ->
                false
            end

          _ ->
            false
        end
    end
  end

  def store_opts(conn, opts), do: conn |> Plug.Conn.assign(:router_opts, opts) |> secure_headers()

  defp secure_headers(conn),
    do:
      Plug.Conn.register_before_send(conn, fn response ->
        response
        |> Plug.Conn.put_resp_header("x-content-type-options", "nosniff")
        |> Plug.Conn.put_resp_header("referrer-policy", "same-origin")
      end)
end
