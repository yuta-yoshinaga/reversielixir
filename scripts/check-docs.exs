# Fail when a module or a public function has no description. `false` counts as one.
# Run it with: mix run --no-start scripts/check-docs.exs
{:ok, modules} = :application.get_key(:reversielixir, :modules)

missing =
  Enum.flat_map(modules, fn module ->
    {:docs_v1, _, _, _, module_doc, _, entries} = Code.fetch_docs(module)

    functions =
      for {{kind, name, arity}, _, _, :none, _} <- entries, kind in [:function, :macro] do
        "#{inspect(module)}.#{name}/#{arity}"
      end

    if module_doc == :none, do: [inspect(module) | functions], else: functions
  end)

if missing != [] do
  IO.puts(:stderr, "Missing descriptions:\n  " <> Enum.join(missing, "\n  "))
  System.halt(1)
end
