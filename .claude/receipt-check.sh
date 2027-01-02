#!/usr/bin/env bash
# Run the repository checks, using Docker when Mix is unavailable.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

if ! command -v mix >/dev/null 2>&1; then
  if [[ ${RECEIPT_CHECK_IN_DOCKER:-} == 1 ]]; then
    echo 'mix is unavailable inside the Elixir container' >&2
    exit 1
  fi
  command -v docker >/dev/null 2>&1 || { echo 'mix and docker are unavailable' >&2; exit 1; }
  exec docker run --rm -u "$(id -u):$(id -g)" \
    -e HOME=/tmp/home -e LANG=C.UTF-8 -e MIX_BUILD_ROOT=/tmp/build -e MIX_DEPS_PATH=/tmp/deps \
    -e RECEIPT_CHECK_IN_DOCKER=1 -v "$root:/app" -w /app elixir:1.19 \
    bash -lc 'mix local.hex --force && mix local.rebar --force && mix deps.get && exec ./.claude/receipt-check.sh "$@"' _ "$@"
fi

mix format --check-formatted
MIX_ENV=test mix compile --warnings-as-errors
[[ ${1:-} != quick ]] || exit 0

# The two halves run at the same time. Measuring the coverage makes the CPU
# search many times slower, so the recorded games run without it.
export MIX_ENV=test
mix test --no-compile --warnings-as-errors test/golden_test.exs &
golden=$!
status=0
mix test --cover --warnings-as-errors test/domain test/adapter test/usecase test/web || status=1
wait "$golden" || status=1
exit "$status"
