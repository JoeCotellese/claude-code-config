# This repo
The top-level `CLAUDE.md` here is the user's global file (symlinked to
`~/.claude/CLAUDE.md`), so anything specific to this repo goes in this file instead.

# Checks
- Run every invariant suite: `make test` (exits non-zero if any suite fails).
- Run one suite: `bash scripts/tests/check_<name>.sh`.
- `make install` links new files under skills/, agents/, docs/, scripts/ and
  output-styles/ into `~/.claude/`. A new file isn't live until it runs.
