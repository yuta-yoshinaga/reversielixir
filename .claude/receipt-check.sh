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
    -e RECEIPT_CHECK_IN_DOCKER=1 -v "$root:/app" -w /app elixir:1.19-slim \
    bash -lc 'mix local.hex --force && mix local.rebar --force && mix deps.get && exec ./.claude/receipt-check.sh "$@"' _ "$@"
fi

mix format --check-formatted
MIX_ENV=test mix compile --warnings-as-errors
if [[ ${1:-} != quick ]]; then
  MIX_ENV=test mix test --cover --warnings-as-errors
fi
