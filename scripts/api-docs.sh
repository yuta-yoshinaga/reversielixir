#!/usr/bin/env bash
# Build API docs and check documentation annotations.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
rm -rf _site
mix docs --warnings-as-errors
chmod -R a+rX _site
mix run --no-start scripts/check-docs.exs
