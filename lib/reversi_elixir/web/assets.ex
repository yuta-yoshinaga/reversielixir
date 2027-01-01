defmodule ReversiElixir.Web.Assets do
  @moduledoc false
  def load(root) do
    root = Path.expand(root)
    files = walk(root, root, %{})
    {:ok, files}
  end

  def serve(conn, files) do
    if conn.method not in ["GET", "HEAD"] do
      conn
      |> Plug.Conn.put_resp_header("cache-control", "no-cache")
      |> Plug.Conn.send_resp(404, "")
    else
      path = if conn.request_path == "/", do: "/index.html", else: conn.request_path

      case Map.get(files, path) do
        nil ->
          conn
          |> Plug.Conn.put_resp_header("cache-control", "no-cache")
          |> Plug.Conn.send_resp(404, "")

        asset ->
          etags =
            Plug.Conn.get_req_header(conn, "if-none-match")
            |> Enum.flat_map(&String.split(&1, ","))
            |> Enum.map(&(String.trim(&1) |> String.trim_leading("W/")))

          conn =
            conn
            |> Plug.Conn.put_resp_header("cache-control", "no-cache")
            |> Plug.Conn.put_resp_header("etag", asset.etag)
            |> Plug.Conn.put_resp_header("content-type", asset.type)

          if "*" in etags or asset.etag in etags,
            do: Plug.Conn.send_resp(conn, 304, ""),
            else:
              Plug.Conn.send_resp(conn, 200, if(conn.method == "HEAD", do: "", else: asset.body))
      end
    end
  end

  defp walk(root, dir, acc) do
    Enum.reduce(File.ls!(dir), acc, fn name, entries ->
      path = Path.join(dir, name)
      expanded = Path.expand(path)

      cond do
        expanded != root and not String.starts_with?(expanded, root <> "/") ->
          entries

        File.dir?(path) ->
          walk(root, path, entries)

        File.regular?(path) ->
          body = File.read!(path)
          key = ("/" <> Path.relative_to(path, root)) |> String.replace("\\", "/")
          etag = :crypto.hash(:sha256, body) |> Base.encode16(case: :lower) |> then(&"\"#{&1}\"")
          type = MIME.from_path(path) || "application/octet-stream"

          type =
            if String.starts_with?(type, "text/") or
                 type in ["application/javascript", "application/json", "image/svg+xml"],
               do: type <> "; charset=utf-8",
               else: type

          Map.put(entries, key, %{body: body, etag: etag, type: type})

        true ->
          entries
      end
    end)
  end
end
