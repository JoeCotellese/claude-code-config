#!/bin/bash
# ABOUTME: Test for the automatic handoff hooks (scripts/auto-handoff.sh, issue #170).
# ABOUTME: Asserts a compacted session is stopped once to write a handoff, and no other session is.

set -u

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HOOK="$REPO_ROOT/scripts/auto-handoff.sh"
SKILL="$REPO_ROOT/skills/handoff/SKILL.md"

fail=0
pass() { printf 'PASS  %s\n' "$1"; }
bad()  { printf 'FAIL  %s\n' "$1"; fail=1; }

TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home"
mkdir -p "$HOME" "$TMP/repo/src"
git init -q "$TMP/repo"

# Runs the hook for event $1 and session $2, merging the JSON object $3 into
# the payload. Sets $out, $err and $code.
run_hook() {
    local payload extra="${3:-}"
    [ -n "$extra" ] || extra='{}'
    payload="$(jq -n --arg e "$1" --arg s "$2" --arg c "$TMP/repo/src" --argjson x "$extra" \
        '{hook_event_name: $e, session_id: $s, cwd: $c, transcript_path: "/logs/\($s).jsonl", permission_mode: "default"} + $x')"
    out="$(printf '%s' "$payload" | bash "$HOOK" 2>"$TMP/err")"
    code=$?
    err="$(cat "$TMP/err")"
}

quiet() { # quiet <name>: the hook allowed the event and printed nothing
    if [ "$code" -eq 0 ] && [ -z "$out" ] && [ -z "$err" ]; then
        pass "$1"
    else
        bad "$1: exit $code, stdout '$out', stderr '$err'"
    fi
}

blocked() { # blocked <name>: the hook returned a block decision
    if [ "$code" -eq 0 ] && [ -z "$err" ] \
        && [ "$(printf '%s' "$out" | jq -r '.decision' 2>/dev/null)" = block ]; then
        pass "$1"
    else
        bad "$1: exit $code, stdout '$out', stderr '$err'"
    fi
}

run_hook Stop never
quiet "AC2 a session that never compacted stops normally"

run_hook PreCompact one '{"trigger":"auto"}'
if [ "$code" -eq 0 ] && [ -z "$err" ] && [ "${#out}" -lt 10000 ]; then
    pass "AC3 PreCompact exits 0 under the output cap"
else
    bad "AC3 PreCompact: exit $code, ${#out} characters, stderr '$err'"
fi
for topic in 'goal' 'failed' 'uncommitted' 'next step'; do
    if printf '%s' "$out" | grep -qi "$topic"; then
        pass "AC3 summary instructions cover: $topic"
    else
        bad "AC3 summary instructions omit: $topic"
    fi
done

run_hook Stop other
quiet "AC2 another session's pending handoff does not block this one"

run_hook Stop one
blocked "AC1 the first stop after a compaction is blocked"
reason="$(printf '%s' "$out" | jq -r '.reason' 2>/dev/null)"
case "$reason" in *handoff*) pass "AC1 reason names the handoff skill" ;; *) bad "AC1 reason omits the handoff skill" ;; esac
case "$reason" in *"$TMP/repo/HANDOFF.md"*) pass "AC1 reason gives the path at the git root" ;; *) bad "AC1 reason omits $TMP/repo/HANDOFF.md" ;; esac
case "$reason" in *"/logs/one.jsonl"*) pass "AC1 reason gives the transcript path" ;; *) bad "AC1 reason omits the transcript path" ;; esac

run_hook Stop one '{"stop_hook_active":true}'
quiet "AC1 the second stop is allowed"

run_hook PreCompact one '{"trigger":"manual"}'
run_hook Stop one
blocked "AC1 a later compaction asks for a fresh handoff"

run_hook PreCompact sub '{"trigger":"auto","agent_id":"agent-1"}'
run_hook Stop sub
quiet "AC4 compaction inside a subagent does not trigger a handoff"

run_hook PreCompact plan '{"trigger":"auto"}'
run_hook Stop plan '{"permission_mode":"plan"}'
quiet "AC5 plan mode stops normally"
run_hook Stop plan
blocked "AC5 the handoff is still pending after plan mode"

mkdir -p "$TMP/plain"
run_hook PreCompact nogit "$(jq -n --arg c "$TMP/plain" '{cwd: $c}')"
run_hook Stop nogit "$(jq -n --arg c "$TMP/plain" '{cwd: $c}')"
case "$out" in *"$TMP/plain/HANDOFF.md"*) pass "outside git the handoff goes in the working directory" ;; *) bad "outside git the reason omits $TMP/plain/HANDOFF.md" ;; esac

if [ -f "$SKILL" ] && grep -q '^## Automatic mode' "$SKILL"; then
    pass "AC6 skills/handoff documents automatic mode"
else
    bad "AC6 skills/handoff is missing or has no automatic mode section"
fi

exit "$fail"
