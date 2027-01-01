defmodule ReversiElixir.Web.ServerTest do
  use ExUnit.Case, async: false
  @moduletag :web

  alias ReversiElixir.Web.{Router, Sessions}

  defp start_server(opts \\ []) do
    {:ok, sessions} = Sessions.start_link([])

    router_opts = [sessions: sessions, picker: &(:rand.uniform(&1) - 1), public_dir: "public"]

    {:ok, server} =
      start_supervised({Bandit, [plug: {Router, router_opts}, port: 0, ip: :loopback] ++ opts})

    {:ok, {_address, port}} = ThousandIsland.listener_info(server)
    {server, sessions, port}
  end

  defp request(port, bytes) do
    {:ok, socket} = :gen_tcp.connect(~c"localhost", port, [:binary, active: false], 2_000)
    :ok = :gen_tcp.send(socket, bytes)
    socket
  end

  defp response(socket) do
    {:ok, data} = :gen_tcp.recv(socket, 0, 2_000)
    data
  end

  test "serves the static page over a real socket" do
    {_server, _sessions, port} = start_server()
    socket = request(port, "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
    reply = response(socket)
    assert reply =~ "HTTP/1.1 200"
    assert reply =~ "func.js"
    :gen_tcp.close(socket)
  end

  test "keeps a connection open for a second request" do
    {_server, _sessions, port} = start_server()
    socket = request(port, "GET /version HTTP/1.1\r\nHost: localhost\r\n\r\n")
    first = response(socket)
    assert first =~ "HTTP/1.1 200"

    :ok =
      :gen_tcp.send(
        socket,
        "GET /version HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"
      )

    second = response(socket)
    assert second =~ "HTTP/1.1 200"
    :gen_tcp.close(socket)
  end

  test "closes an incomplete request after the configured read timeout" do
    {_server, _sessions, port} = start_server(thousand_island_options: [read_timeout: 150])
    socket = request(port, "GET / HTTP/1.1\r\nHost: localhost\r\n")
    assert {:ok, reply} = :gen_tcp.recv(socket, 0, 2_000)
    assert reply =~ "HTTP/1.1 408"
    :gen_tcp.close(socket)
  end

  test "shutdown waits for an in-flight request to finish" do
    parent = self()

    {:ok, server} =
      Bandit.start_link(
        plug: {ReversiElixir.Web.ServerTest.SlowPlug, parent},
        port: 0,
        ip: :loopback
      )

    {:ok, {_address, port}} = ThousandIsland.listener_info(server)
    socket = request(port, "GET /slow HTTP/1.1\r\nHost: localhost\r\n\r\n")
    assert_receive {:request_started, request_pid}
    stopper = Task.async(fn -> Supervisor.stop(server, :normal, 2_000) end)
    send(request_pid, :release_request)
    assert response(socket) =~ "HTTP/1.1 200"
    assert :ok = Task.await(stopper)
    :gen_tcp.close(socket)
  end
end

defmodule ReversiElixir.Web.ServerTest.SlowPlug do
  @moduledoc "Holds a socket request until the test releases it."
  @behaviour Plug
  def init(parent), do: parent

  def call(conn, parent) do
    send(parent, {:request_started, self()})
    receive do: (:release_request -> :ok)
    Plug.Conn.send_resp(conn, 200, "finished")
  end
end
