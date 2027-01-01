defmodule ReversiElixir.Web.RouterTest do
  use ExUnit.Case, async: true
  @moduletag :web
  alias ReversiElixir.Web.{GameCookie, Router, Sessions}

  setup do
    {:ok, sessions} = Sessions.start_link([])
    picker = &(:rand.uniform(&1) - 1)
    opts = Router.init(sessions: sessions, picker: picker, public_dir: "public")
    {:ok, sessions: sessions, opts: opts}
  end

  defp request(opts, method, path, headers \\ [], body \\ "") do
    conn = Plug.Test.conn(method, path, body)
    conn = Enum.reduce(headers, conn, fn {k, v}, c -> Plug.Conn.put_req_header(c, k, v) end)
    Router.call(conn, opts)
  end

  test "first command sets cookies with exact attributes and JSON content type", %{opts: opts} do
    conn =
      request(
        opts,
        "POST",
        "/FrontController",
        [{"content-type", "application/x-www-form-urlencoded"}],
        "func=setSetting&para=%7B%22Mode%22%3A1%7D"
      )

    [session, game] = Plug.Conn.get_resp_header(conn, "set-cookie")

    assert session =~
             ~r/^cookie-name=[0-9a-f]{64}; Path=\/; Max-Age=2592000; HttpOnly; SameSite=Lax$/

    assert game =~
             ~r/^reversi-game=2\.1\.1\.1\.1\.1\.1\.8\.0\.; Path=\/FrontController; Max-Age=2592000; HttpOnly; SameSite=Lax$/

    assert Plug.Conn.get_resp_header(conn, "content-type") == ["application/json"]
    assert conn.status == 200
  end

  test "lost game conflict emits no cookies", %{opts: opts} do
    conn =
      request(
        opts,
        "POST",
        "/FrontController",
        [{"cookie", "cookie-name=" <> String.duplicate("a", 64)}],
        "func=redraw"
      )

    assert conn.status == 409
    assert Plug.Conn.get_resp_header(conn, "set-cookie") == []
  end

  test "unknown commands and cross site requests have contract statuses", %{opts: opts} do
    assert request(opts, "POST", "/FrontController", [], "func=unknown").status == 200

    cross =
      request(
        opts,
        "POST",
        "/FrontController",
        [{"origin", "https://elsewhere.test"}],
        "func=unknown"
      )

    assert cross.status == 403
  end

  test "static files are cached for revalidation and common headers are present", %{opts: opts} do
    conn = request(opts, "GET", "/manifest.json")
    assert conn.status == 200
    assert Plug.Conn.get_resp_header(conn, "cache-control") == ["no-cache"]
    [etag] = Plug.Conn.get_resp_header(conn, "etag")
    again = request(opts, "GET", "/manifest.json", [{"if-none-match", etag}])
    assert again.status == 304
    assert Plug.Conn.get_resp_header(again, "x-content-type-options") == ["nosniff"]
    assert Plug.Conn.get_resp_header(again, "referrer-policy") == ["same-origin"]
  end

  test "https origin without an explicit port matches the host", %{opts: opts} do
    conn = Plug.Test.conn("POST", "/FrontController", "func=unknown")
    conn = %{conn | host: "example.com"}
    conn = Plug.Conn.put_req_header(conn, "origin", "https://example.com")
    conn = Router.call(conn, opts)

    assert conn.status == 200
  end

  test "explicit origin ports are compared without rewriting them", %{opts: opts} do
    matching = Plug.Test.conn("POST", "/FrontController", "func=unknown")
    matching = %{matching | host: "example.com", port: 8443}
    matching = Plug.Conn.put_req_header(matching, "origin", "https://example.com:8443/path")
    assert Router.call(matching, opts).status == 200

    mismatched = Plug.Conn.put_req_header(matching, "origin", "https://example.com:443/path")
    assert Router.call(mismatched, opts).status == 403
  end

  test "damaged saved games with a session are lost and do not create sessions", %{
    opts: opts,
    sessions: sessions
  } do
    before = Sessions.size(sessions)

    conn =
      request(
        opts,
        "POST",
        "/FrontController",
        [{"cookie", "cookie-name=#{String.duplicate("a", 64)}; reversi-game=broken"}],
        "func=redraw"
      )

    assert conn.status == 409
    assert Plug.Conn.get_resp_header(conn, "set-cookie") == []
    assert Sessions.size(sessions) == before
  end

  test "a damaged saved game without a session starts a new game", %{opts: opts} do
    conn =
      request(
        opts,
        "POST",
        "/FrontController",
        [{"cookie", "reversi-game=broken"}],
        "func=redraw"
      )

    assert conn.status == 200
  end

  test "head replies keep the full static content length", %{opts: opts} do
    get = request(opts, "GET", "/manifest.json")
    head = request(opts, "HEAD", "/manifest.json")
    assert head.status == 200
    assert head.resp_body == ""

    assert Plug.Conn.get_resp_header(head, "content-length") == [
             Integer.to_string(byte_size(get.resp_body))
           ]
  end

  test "game cookies use lowercase base36 and restore chronological moves", %{opts: opts} do
    picker = opts.picker
    game = ReversiElixir.Domain.Game.new(picker)

    {:ok, game} =
      ReversiElixir.Domain.Game.start(game, %ReversiElixir.Domain.Setting{mode: 1, size: 16})

    game = ReversiElixir.Domain.Game.play(game, 5, 7)
    encoded = GameCookie.encode(game)
    assert encoded == String.downcase(encoded)
    assert {:ok, restored} = GameCookie.decode(encoded, picker)
    assert ReversiElixir.Domain.Game.moves(restored) == ReversiElixir.Domain.Game.moves(game)
    assert :error = GameCookie.decode("2.+1.1.1.1.1.1.8.0.", picker)
    assert :error = GameCookie.decode("2.1.1.1.1.1.1.16.0.0A", picker)
  end

  test "a missing server session resumes from the saved game cookie", %{opts: opts} do
    first =
      request(opts, "POST", "/FrontController", [], "func=setSetting&para=%7B%22Mode%22%3A1%7D")

    [session_cookie, game_cookie] = Plug.Conn.get_resp_header(first, "set-cookie")

    sid =
      session_cookie
      |> String.split("=", parts: 2)
      |> Enum.at(1)
      |> String.split(";", parts: 2)
      |> hd()

    saved =
      game_cookie
      |> String.split("=", parts: 2)
      |> Enum.at(1)
      |> String.split(";", parts: 2)
      |> hd()

    resumed =
      request(
        opts,
        "POST",
        "/FrontController",
        [{"cookie", "cookie-name=unknown; reversi-game=#{saved}"}],
        "func=redraw"
      )

    assert resumed.status == 200
    [new_session | _] = Plug.Conn.get_resp_header(resumed, "set-cookie")
    refute new_session =~ sid
  end

  test "secure cookies and the common headers are emitted", %{opts: opts} do
    conn =
      request(opts, "POST", "/FrontController", [{"x-forwarded-proto", "https"}], "func=reset")

    assert Enum.all?(
             Plug.Conn.get_resp_header(conn, "set-cookie"),
             &String.contains?(&1, "; Secure")
           )

    assert Plug.Conn.get_resp_header(conn, "x-content-type-options") == ["nosniff"]
    assert Plug.Conn.get_resp_header(conn, "referrer-policy") == ["same-origin"]
  end

  test "first duplicate cookie wins and unrelated non-ASCII cookies are harmless", %{opts: opts} do
    started = request(opts, "POST", "/FrontController", [], "func=reset")
    [session | _] = Plug.Conn.get_resp_header(started, "set-cookie")

    sid =
      session |> String.split("=", parts: 2) |> Enum.at(1) |> String.split(";", parts: 2) |> hd()

    conn =
      request(
        opts,
        "POST",
        "/FrontController",
        [{"cookie", "cookie-name=#{sid}; cookie-name=unknown; other-cookie=日本語"}],
        "func=redraw"
      )

    assert conn.status == 200
  end

  test "the version endpoint is plain text and is not cached", %{opts: opts} do
    conn = request(opts, "GET", "/version")
    assert conn.status == 200
    assert Plug.Conn.get_resp_header(conn, "content-type") == ["text/plain; charset=utf-8"]
    assert Plug.Conn.get_resp_header(conn, "cache-control") == ["no-store"]
    assert String.ends_with?(conn.resp_body, "\n")
  end

  test "ended games remain available for redraw and expire only the game cookie", %{
    opts: opts,
    sessions: sessions
  } do
    game = %{ReversiElixir.Domain.Game.new(opts.picker) | ended: true}
    {id, pid} = Sessions.create(sessions, game)

    conn =
      request(opts, "POST", "/FrontController", [{"cookie", "cookie-name=#{id}"}], "func=redraw")

    assert conn.status == 200
    assert {:ok, ^pid} = Sessions.find(sessions, id)
    [_, game_cookie] = Plug.Conn.get_resp_header(conn, "set-cookie")
    assert game_cookie =~ "reversi-game=;"
    assert game_cookie =~ "Max-Age=0"
  end

  test "a crashed stored game returns 500, is removed, and later restores from its cookie", %{
    opts: opts,
    sessions: sessions
  } do
    safe_game = ReversiElixir.Domain.Game.new(opts.picker)

    broken = %{
      safe_game
      | setting: %ReversiElixir.Domain.Setting{mode: 0, player: :white},
        picker: fn _ -> raise "picker failed" end
    }

    {id, pid} = Sessions.create(sessions, broken)
    ref = Process.monitor(pid)
    cookie = "cookie-name=#{id}; reversi-game=#{GameCookie.encode(safe_game)}"
    failed = request(opts, "POST", "/FrontController", [{"cookie", cookie}], "func=reset")
    assert failed.status == 500
    assert_receive {:DOWN, ^ref, :process, ^pid, _reason}
    resumed = request(opts, "POST", "/FrontController", [{"cookie", cookie}], "func=redraw")
    assert resumed.status == 200
  end

  test "commands for one session run in order", %{opts: opts} do
    start =
      request(opts, "POST", "/FrontController", [], "func=setSetting&para=%7B%22Mode%22%3A1%7D")

    [session, _saved] = Plug.Conn.get_resp_header(start, "set-cookie")
    cookie = session |> String.split(";", parts: 2) |> hd()
    parent = self()

    tasks =
      for _ <- 1..4 do
        Task.async(fn ->
          reply =
            request(
              opts,
              "POST",
              "/FrontController",
              [{"cookie", cookie}],
              "func=reversiPlay&y=2&x=4"
            )

          send(parent, {:reply, reply.status})
        end)
      end

    Enum.each(tasks, &Task.await/1)

    statuses =
      Enum.map(1..4, fn _ ->
        receive do
          {:reply, status} -> status
        end
      end)

    assert statuses == List.duplicate(200, 4)
    redraw = request(opts, "POST", "/FrontController", [{"cookie", cookie}], "func=redraw")
    assert redraw.status == 200
    assert redraw.resp_body =~ "1e3"
  end

  test "a waiting game does not block another session", %{opts: opts, sessions: sessions} do
    {id, pid} = Sessions.create(sessions, ReversiElixir.Domain.Game.new(opts.picker))
    :ok = :sys.suspend(pid)

    waiting =
      Task.async(fn ->
        request(
          opts,
          "POST",
          "/FrontController",
          [{"cookie", "cookie-name=#{id}"}],
          "func=redraw"
        )
      end)

    other = request(opts, "POST", "/FrontController", [], "func=unknown")
    :ok = :sys.resume(pid)
    assert Task.await(waiting).status == 200
    assert other.status == 200
  end

  test "evicting a game during a request resumes from the saved cookie" do
    {:ok, sessions} = Sessions.start_link(limit: 1, cleanup_interval: 60_000)
    opts = Router.init(sessions: sessions, picker: &(:rand.uniform(&1) - 1), public_dir: "public")
    game = ReversiElixir.Domain.Game.new(opts.picker)
    {id, pid} = Sessions.create(sessions, game)
    cookie = "cookie-name=#{id}; reversi-game=#{GameCookie.encode(game)}"
    :ok = :sys.suspend(pid)

    waiting =
      Task.async(fn ->
        request(opts, "POST", "/FrontController", [{"cookie", cookie}], "func=redraw")
      end)

    _ = Sessions.create(sessions, ReversiElixir.Domain.Game.new(opts.picker))

    resume =
      try do
        :sys.resume(pid)
      catch
        :exit, _ -> :noproc
      end

    assert resume in [:ok, :noproc, {:error, :noproc}]
    assert Task.await(waiting).status == 200
  end

  test "malformed setting returns 400 without changing the next redraw", %{opts: opts} do
    start =
      request(opts, "POST", "/FrontController", [], "func=setSetting&para=%7B%22Mode%22%3A1%7D")

    cookies =
      start
      |> Plug.Conn.get_resp_header("set-cookie")
      |> Enum.map(&(String.split(&1, ";", parts: 2) |> hd()))
      |> Enum.join("; ")

    before = request(opts, "POST", "/FrontController", [{"cookie", cookies}], "func=redraw")

    bad =
      request(
        opts,
        "POST",
        "/FrontController",
        [{"cookie", cookies}],
        "func=setSetting&para=%7B%22Mode%22%3A1%2C%22MasuCnt%22%3A21%7D"
      )

    after_reply = request(opts, "POST", "/FrontController", [{"cookie", cookies}], "func=redraw")
    assert bad.status == 400
    assert before.resp_body == after_reply.resp_body
  end
end
