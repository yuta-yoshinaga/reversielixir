# Compares the replies with those of reversigo, byte for byte.
#
# The records in test/golden/ come from reversigo with a fixed sequence in place
# of its random numbers. Never change them, or this file, to match the code.

defmodule ReversiElixir.Golden do
  @moduledoc false
  import Bitwise
  import ExUnit.Assertions
  import Plug.Conn
  import Plug.Test, only: [conn: 3]

  alias ReversiElixir.Adapter.Controller
  alias ReversiElixir.Domain.Game
  alias ReversiElixir.Web.{Router, Sessions}

  @dir Path.join(__DIR__, "golden")
  @public Path.expand("../public", __DIR__)

  def read(name), do: File.read!(Path.join(@dir, name))

  def games(kind) do
    read("cpu_games.jsonl")
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
    |> Enum.filter(&String.starts_with?(&1["name"], kind))
  end

  @doc "The fixed sequence of the records: 64 bits that wrap around."
  def sequence(seed) do
    {:ok, state} = Agent.start_link(fn -> seed end)

    fn n ->
      Agent.get_and_update(state, fn old ->
        new = old * 6_364_136_223_846_793_005 + 1_442_695_040_888_963_407 &&& 0xFFFFFFFFFFFFFFFF
        {rem(new >>> 33, n), new}
      end)
    end
  end

  def digest(text), do: binary_part(hex(text), 0, 16)
  def hex(text), do: Base.encode16(:crypto.hash(:sha256, text), case: :lower)

  # --- A player that talks to the controller, without HTTP ---

  def controller(seed) do
    picker = sequence(seed)
    %{picker: picker, game: Game.new(picker)}
  end

  def command(%{game: game} = player, form) do
    {status, body, game} = Controller.execute(URI.decode_query(form), game, false)
    code = %{ok: 200, bad_request: 400, conflict: 409}[status]
    {%{status: code, body: body, cookie: nil}, %{player | game: game}}
  end

  # --- A player that keeps cookies the way a browser does ---

  def browser(seed) do
    {:ok, sessions} = Sessions.start_link([])
    opts = Router.init(sessions: sessions, picker: sequence(seed), public_dir: @public)
    %{opts: opts, cookies: %{}}
  end

  def post(%{opts: opts, cookies: cookies} = player, form) do
    conn =
      conn(:post, "/FrontController", form)
      |> put_req_header("content-type", "application/x-www-form-urlencoded")

    line = Enum.map_join(cookies, "; ", fn {name, value} -> "#{name}=#{value}" end)
    conn = if line == "", do: conn, else: put_req_header(conn, "cookie", line)
    conn = Router.call(conn, opts)
    lines = get_resp_header(conn, "set-cookie")

    cookies =
      Enum.reduce(lines, cookies, fn line, cookies ->
        [name, rest] = String.split(line, "=", parts: 2)

        if String.contains?(line, "; Max-Age=0"),
          do: Map.delete(cookies, name),
          else: Map.put(cookies, name, rest |> String.split(";") |> hd())
      end)

    reply = %{
      status: conn.status,
      body: IO.iodata_to_binary(conn.resp_body),
      cookie: Enum.find(lines, "", &String.starts_with?(&1, "reversi-game=")),
      type: get_resp_header(conn, "content-type")
    }

    assert reply.type == ["application/json"]
    {reply, %{player | cookies: cookies}}
  end

  def drop_session(player), do: %{player | cookies: Map.delete(player.cookies, "cookie-name")}

  # --- Scripts that run through either of them ---

  def replay(game, :controller) do
    Enum.reduce(Enum.with_index(game["steps"]), controller(game["seed"]), fn {step, i}, player ->
      # Without its session an unfinished game comes back from its cookie.
      player =
        if step["drop_session"] && player.game.ended,
          do: %{player | game: Game.new(player.picker)},
          else: player

      {reply, player} = command(player, step["form"])
      check(game, i, step, reply, [:status, :body])
      player
    end)
  end

  def replay(game, :web) do
    Enum.reduce(Enum.with_index(game["steps"]), browser(game["seed"]), fn {step, i}, player ->
      player = if step["drop_session"], do: drop_session(player), else: player
      {reply, player} = post(player, step["form"])
      check(game, i, step, reply, [:status, :body, :cookie])
      player
    end)
  end

  defp check(game, i, step, reply, fields) do
    got = %{
      status: reply.status,
      body: digest(reply.body),
      cookie: if(reply.cookie in [nil, ""], do: "", else: digest(reply.cookie))
    }

    want = %{status: step["status"], body: step["body"], cookie: step["cookie"]}

    if Map.take(got, fields) != Map.take(want, fields) do
      wrong = Enum.filter(fields, &(got[&1] != want[&1]))

      flunk("""
      #{game["name"]} step #{i} (#{step["form"]}) differs from reversigo in #{inspect(wrong)}
      status: #{reply.status}, recorded #{step["status"]}
      cookie: #{reply.cookie}
      body: #{String.slice(reply.body, 0, 2000)}
      """)
    end
  end

  def two_players(size),
    do: "func=setSetting&para=%7B%22Mode%22%3A1%2C%22MasuCnt%22%3A#{size}%7D"

  def play(y, x), do: "func=reversiPlay&y=#{y}&x=#{x}"

  def transcript(player, send) do
    steps = [
      {"no command", ""},
      {"unknown command", "func=unknown"},
      {"setSetting", two_players(8)},
      {"black 2,4", play(2, 4)},
      {"white 2,5", play(2, 5)},
      {"illegal 0,0", play(0, 0)},
      {"off board 8,0", play(8, 0)},
      {"reset", "func=reset"}
    ]

    {text, _} =
      Enum.map_reduce(steps, player, fn {name, form}, player ->
        {%{status: 200, body: body}, player} = send.(player, form)
        {"== #{name}\n#{body}\n", player}
      end)

    Enum.join(text)
  end

  @doc "Tries every square in turn until the game ends, as the Go test does."
  def full_game(player, send) do
    {%{body: body}, player} = send.(player, two_players(6))
    sweep(player, send, [body], 0)
  end

  defp sweep(player, send, bodies, moves) do
    {player, bodies, count, ended} =
      Enum.reduce_while(0..35, {player, bodies, moves, false}, fn square, {player, all, n, _} ->
        {%{body: body}, player} = send.(player, play(div(square, 6), rem(square, 6)))
        n = if String.contains?(body, "そのマスには置けません。"), do: n, else: n + 1
        ended = String.contains?(body, "ゲーム終了")
        {if(ended, do: :halt, else: :cont), {player, [body | all], n, ended}}
      end)

    cond do
      ended -> "moves=#{count} sha256=#{bodies |> Enum.reverse() |> Enum.join() |> hex()}\n"
      count == moves -> flunk("the game did not end after #{count} moves")
      true -> sweep(player, send, bodies, count)
    end
  end
end

for {layer, send} <- [controller: :command, web: :post] do
  defmodule Module.concat(ReversiElixir.GoldenTest, "#{layer}_scripts") do
    use ExUnit.Case, async: true
    alias ReversiElixir.Golden

    @moduletag layer
    @layer layer
    @send send

    defp player, do: if(@layer == :web, do: Golden.browser(1), else: Golden.controller(1))
    defp send_form(player, form), do: apply(Golden, @send, [player, form])

    test "two-player replies match reversigo" do
      got = Golden.transcript(player(), &send_form/2)
      want = Golden.read("two_player.golden")

      for {got, want} <- Enum.zip(String.split(got, "\n"), String.split(want, "\n")),
          do: assert(got == want)

      assert got == want
    end

    test "a full game matches reversigo" do
      assert Golden.full_game(player(), &send_form/2) == Golden.read("full_game.golden")
    end
  end

  # Separate modules run at the same time, so the games of a kind are split up.
  for {kind, count, parts} <- [
        {"mode0-type0-", 24, 2},
        {"mode0-type1-", 24, 2},
        {"mode0-type2-", 24, 12},
        {"mode0-type3-", 24, 4},
        {"mode1-", 6, 3}
      ],
      part <- 1..parts do
    defmodule Module.concat(ReversiElixir.GoldenTest, "#{layer}_#{kind}#{part}") do
      use ExUnit.Case, async: true
      alias ReversiElixir.Golden

      @moduletag layer
      @moduletag timeout: 300_000
      @layer layer
      @kind kind
      @count count
      @part part
      @parts parts

      test "recorded games of #{kind} match reversigo, part #{part} of #{parts}" do
        games = Golden.games(@kind)
        assert length(games) == @count

        games
        |> Enum.drop(@part - 1)
        |> Enum.take_every(@parts)
        |> Enum.each(&Golden.replay(&1, @layer))
      end
    end
  end
end
