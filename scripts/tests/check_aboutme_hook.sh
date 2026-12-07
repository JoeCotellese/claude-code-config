#!/bin/bash
# ABOUTME: Test for the ABOUTME PostToolUse hook (scripts/check-aboutme.sh).
# ABOUTME: Asserts it blocks code files written without an ABOUTME header and passes everything else.

set -u

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HOOK="$REPO_ROOT/scripts/check-aboutme.sh"

fail=0
pass() { printf 'PASS  %s\n' "$1"; }
bad()  { printf 'FAIL  %s\n' "$1"; fail=1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Runs the hook for a Write of $1 and sets $code and $err.
run_hook() {
    local payload
    payload="$(jq -n --arg p "$1" --arg t "${2:-Write}" '{tool_name: $t, tool_input: {file_path: $p}}')"
    err="$(printf '%s' "$payload" | bash "$HOOK" 2>&1 >/dev/null)"
    code=$?
}

expect() { # expect <name> <want-code> <want-stderr: empty|nonempty>
    if [ "$code" -ne "$2" ]; then
        bad "$1: exit $code, want $2"
    elif [ "$3" = empty ] && [ -n "$err" ]; then
        bad "$1: unexpected stderr: $err"
    elif [ "$3" = nonempty ] && [ -z "$err" ]; then
        bad "$1: no stderr message for Claude"
    else
        pass "$1"
    fi
}

printf 'print("hi")\n' > "$TMP/bare.py"
run_hook "$TMP/bare.py"
expect "python file without ABOUTME is blocked" 2 nonempty
case "$err" in *"$TMP/bare.py"*) pass "block message names the file" ;; *) bad "block message does not name the file" ;; esac

printf '# ABOUTME: Says hi.\n# ABOUTME: Prints one line.\nprint("hi")\n' > "$TMP/ok.py"
run_hook "$TMP/ok.py"
expect "python file with ABOUTME passes" 0 empty

printf '#!/bin/bash\n# ABOUTME: Runs a thing.\n# ABOUTME: Exits zero.\ntrue\n' > "$TMP/ok.sh"
run_hook "$TMP/ok.sh"
expect "ABOUTME after a shebang passes" 0 empty

printf 'all:\n\ttrue\n' > "$TMP/Makefile"
run_hook "$TMP/Makefile"
expect "Makefile without ABOUTME is blocked" 2 nonempty

printf '{"a": 1}\n' > "$TMP/data.json"
run_hook "$TMP/data.json"
expect "JSON file is exempt" 0 empty

printf '# Notes\n' > "$TMP/notes.md"
run_hook "$TMP/notes.md"
expect "markdown file is exempt" 0 empty

run_hook "$TMP/missing.py"
expect "nonexistent file passes" 0 empty

run_hook "$TMP/bare.py" Edit
expect "Edit of an existing file is not checked" 0 empty

exit "$fail"
