---
globs: ["**/*.ex", "**/*.exs"]
---
# Elixir Development Rules

- Format Elixir files with `mix format`.
- Compile tests with `MIX_ENV=test mix compile --warnings-as-errors`.
- Follow TDD: write a failing test, make it pass, then refactor.
- Run focused tests with `MIX_ENV=test mix test <path>`.
- Dependencies point inward: web -> adapter -> domain.
- Keep tests deterministic by replacing randomness with a `picker`.
- Do not change `test/golden/` expectations or `golden_test.exs` to fit implementation behavior.
- Keep line coverage at 80% or higher.
- Avoid `--slowest` and `--trace` in routine runs because they serialize tests.
