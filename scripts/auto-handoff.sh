#!/bin/bash
# ABOUTME: Hook body for PreCompact and Stop that gets a handoff written after a session compacts.
# ABOUTME: PreCompact steers the summary and marks the session; Stop then asks for HANDOFF.md once.

set -euo pipefail

payload="$(cat)"
field() { printf '%s' "$payload" | jq -r "$1 // empty"; }

session="$(field .session_id)"
[ -n "$session" ] || exit 0
# A subagent's compaction says nothing about the state of the main session.
[ -z "$(field .agent_id)" ] || exit 0

pending_dir="$HOME/.claude/state/handoff-pending"
marker="$pending_dir/$session"

case "$(field .hook_event_name)" in
PreCompact)
    mkdir -p "$pending_dir"
    touch "$marker"
    cat <<'INSTRUCTIONS'
A handoff document will be written from this summary, so keep these in full:
- The user's end goal, and any constraints or decisions the user stated.
- What works and what is broken, with error messages quoted verbatim.
- Every approach that failed, and the root cause of each failure.
- The current branch, uncommitted changes, and the files in play with paths.
- The exact next steps, with commands.
INSTRUCTIONS
    ;;
Stop)
    [ -f "$marker" ] || exit 0
    # Plan mode cannot write files, so leave the handoff pending.
    [ "$(field .permission_mode)" != plan ] || exit 0

    cwd="$(field .cwd)"
    root="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)" || root="$cwd"

    # Remove the marker before blocking, so a session is never blocked twice.
    rm -f "$marker"
    jq -n --arg file "$root/HANDOFF.md" --arg transcript "$(field .transcript_path)" '{
        decision: "block",
        reason: ("This session compacted, so write a handoff before stopping. Run the handoff skill in automatic mode. Write to \($file). The full transcript is \($transcript). Do not start other work. If you do more work in this session later, update the file before you finish.")
    }'
    ;;
esac
