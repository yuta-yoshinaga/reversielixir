# ReversiElixir

## Overview

ReversiElixir serves a browser Reversi game. The Elixir server applies game rules, chooses CPU moves, and returns JSON drawing instructions to the shared page.

## Requirements

Use Elixir 1.19 and OTP 28 or later. Docker is needed to build and smoke test the production image.

## Commands

- `PORT=8080 mix run --no-halt` starts the server from the repository root.
- `mix test` runs the ExUnit tests.
- `./.claude/receipt-check.sh` runs formatting, compilation, and tests; add `quick` to skip tests.
- `scripts/shared-page.sh check` checks the shared page copy.
- `scripts/smoke-image.sh reversielixir` checks a built Docker image.

## Architecture

`lib/reversi_elixir/domain/` contains game rules, CPU behavior, and games. `lib/reversi_elixir/adapter/` interprets requests and builds JSON. `lib/reversi_elixir/web/` handles HTTP, sessions, cookies, and static files. `lib/reversi_elixir/application.ex` starts the application.

The page and server contract is the request and response format used by `public/` and the adapter.

## Testing

`test/golden_test.exs` checks server responses and cookies against the records in `test/golden/`. Those records were captured from v1.9.3. Do not change the golden records or `golden_test.exs` to fit implementation behavior.

`public/` is a copy of the tag in `scripts/shared-page.version`. Do not edit `public/` directly. Make page changes in reversigo, then sync the approved tag with `scripts/shared-page.sh sync <tag>`.

## Core principles

- Keep server behavior aligned with the recorded golden games.
- Preserve the shared page and server request and response contract.
- Keep the game process state recoverable from its browser cookie.
