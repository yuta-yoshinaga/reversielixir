# ReversiElixir

## Overview

ReversiElixir serves a browser Reversi game. The Elixir server applies game rules, chooses CPU moves, and returns JSON drawing instructions to the shared page.

## Requirements

Use Elixir 1.19 and OTP 28 or later. Docker is needed to build and smoke test the production image. Node.js 26 and npm are needed for the shared page browser tests.

## Commands

- `PORT=8080 mix run --no-halt` starts the server from the repository root.
- `mix test` runs the ExUnit tests.
- `./.claude/receipt-check.sh` runs formatting, compilation, and tests; add `quick` to skip tests.
- `scripts/api-docs.sh` builds the API documentation in `_site/`.
- `scripts/shared-page.sh check` checks the shared page copy.
- `scripts/smoke-image.sh reversielixir` checks a built Docker image.
- `scripts/hooks-test.sh` tests shared hooks and repository hooks.
- `scripts/shared-hooks.sh check` checks shared hook copies.

## Architecture

`lib/reversi_elixir/domain/` contains game rules, CPU behavior, and games. `lib/reversi_elixir/usecase/` coordinates game operations. `lib/reversi_elixir/adapter/` interprets requests and builds JSON. `lib/reversi_elixir/web/` handles HTTP, sessions, cookies, and static files. `lib/reversi_elixir/application.ex` starts the application. Dependencies point inward: web → adapter → usecase → domain.

The page and server contract is the request and response format used by `public/` and the adapter. The session store is in memory; old format 1 cookies are not read. `/version` returns `RENDER_GIT_COMMIT`.

`public/` is a copy of the tag in `scripts/shared-page.version`. Do not edit it here. Make page changes in reversigo, then run `scripts/shared-page.sh sync <tag>`.

## Shared hooks

The files in `.claude/hooks/shared-hooks.manifest` are exact copies from repo-standards, at the commit in `scripts/shared-hooks.conf`. CI fails when a copy differs. Change them in repo-standards, then run `scripts/shared-hooks.sh sync <SHA>` here with a commit of its `main`. Run `scripts/hooks-test.sh` after changing `.claude/` or `.agents/`.

The direction of dependencies follows `docs/design.md` of repo-standards. CI checks it with `scripts/check_design.py` from there.

## Renovate

Renovate tracks the Elixir Docker image versions in `Dockerfile` and `.claude/receipt-check.sh`, and groups their updates as `elixir-toolchain`. There are no manually maintained image digests; Renovate handles Docker digest pinning.

## Skills, agents, and rules

Repository guidance lives in `.agents/` and `.claude/`. Follow the skills, agents, and rules available there when they apply to the task.

## Testing

`test/golden_test.exs` checks server responses and cookies against the records in `test/golden/`, captured from reversigo v1.9.3. Do not change the records or `golden_test.exs` to fit implementation behavior.

Run the relevant ExUnit tests with `mix test`, and use `scripts/shared-page.sh check` after page-related changes. CI also builds and smoke tests the Docker image and runs the shared page browser tests against this server.

## Git workflow

`develop` is the default branch and the target for pull requests. A push to `master` deploys production and creates a GitHub Release. Pushes, pull requests, and merges require an explicit instruction in the current session.

The Verify Deploy workflow checks production after pushes to `master` and daily. The Vulnerability Check workflow runs Hex Audit on pull requests to `develop` or `master`, weekly, and when started manually.

Render deploys `master` using the root Dockerfile. The service is `reversielixir`, its health check is `/`, and its Build Filter is `Dockerfile, .dockerignore, mix.exs, mix.lock, lib/**, public/**`. When adding a file used by the image, add it to this list and to Render's Build Filter. When changing Render's Build Filter, update `scripts/verify-deploy.sh` to keep its site file list in sync.

`/version` returns the commit that is running.

`.github/workflows/api-docs.yml` builds documentation with ExDoc and publishes it at https://yuta-yoshinaga.github.io/reversielixir/ on every push to `develop`.

## Commit message format

Use Conventional Commits: `<type>[optional scope]: <description>`. Use a short, lowercase, imperative description without a period. Common types are `feat`, `fix`, `refactor`, `perf`, `docs`, `test`, `ci` and `chore`.

## Core principles

- Keep server behavior aligned with the recorded golden games.
- Keep the shared page unchanged in this repository; update it in reversigo and sync its release tag.
- Preserve the page and server request and response contract.
- Keep a game recoverable from its browser cookie: sessions live in memory, and the free Render instance stops when idle.
- Keep production image inputs in sync with Render's Build Filter.
