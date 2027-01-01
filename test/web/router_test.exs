defmodule ReversiElixir.Web.RouterTest do
  use ExUnit.Case, async: true
  alias ReversiElixir.Web.{Router, Sessions}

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
end
