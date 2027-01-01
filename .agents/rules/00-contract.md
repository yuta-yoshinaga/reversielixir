---
trigger: always_on
---
# Contract Rules

- Do not commit, push, reset, checkout, stash, or restore. Preserve existing uncommitted changes.
- Delete temporary work files when finished.
- Add a unit test with every implementation change.
- Verify written code before reporting. Run `.claude/receipt-check.sh` for formatting, compilation, and tests when the task scope calls for it.
- Restore any negative control and rerun the test in the restored state.
- Report commands that fail to start as setup errors, not test failures.
- Use `grep` for searches; `rg` is not installed.
- Finish by reporting `git status --porcelain` and `git log --oneline -1`.
- If a requested condition appears wrong, explain why rather than silently changing it.
