---
name: mutation-proof
description: Check that a focused ExUnit test detects a one-literal mutation and restore the source bytes exactly.
allowed-tools: Read, Grep, Glob, Bash
argument-hint: "<file> <old-literal> <new-literal> -- <test command...>"
---

# Mutation Proof

Use a small change that should break a real assertion and run its focused ExUnit test:

```bash
bash .claude/skills/mutation-proof/scripts/mutate.sh lib/reversi_elixir/domain/board.ex 'n in 6..20' 'n in 8..20' -- env MIX_ENV=test mix test test/domain/board_test.exs
```

The old literal must occur exactly once. The script restores the original bytes, including CRLF, before the baseline run. It sums every ExUnit summary line, including singular `test`/`failure` forms, optional excluded or skipped counts, and ANSI color codes. Execution count includes all tests, including failed tests. `PROVEN` requires at least one executed test and at least one failure after mutation, then a successful restored run. A successful mutated command with tests executed is `NOT PROVEN`. Zero executed tests, or a mutated command that fails without a failed test, is `INCONCLUSIVE`. A failed restored command is `BROKEN BASELINE`. All outcomes except `PROVEN` exit 1. An ambiguous literal exits 3 without editing the file.
