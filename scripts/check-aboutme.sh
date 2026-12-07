#!/bin/bash
# ABOUTME: PostToolUse hook that enforces the two-line ABOUTME header on newly written code files.
# ABOUTME: Exits 2 with a stderr message (fed back to Claude) when the header is missing.

input="$(cat)"
tool="$(printf '%s' "$input" | jq -r '.tool_name // empty')"
path="$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty')"

[ "$tool" = "Write" ] || exit 0
[ -n "$path" ] && [ -f "$path" ] || exit 0

name="$(basename "$path")"
case "$name" in
    Makefile|Dockerfile|Justfile) ;;
    *.py|*.sh|*.bash|*.zsh|*.fish|*.js|*.jsx|*.mjs|*.cjs|*.ts|*.tsx|*.swift|*.rb|*.go|*.rs|*.java|*.kt|*.kts|*.c|*.h|*.cc|*.cpp|*.hpp|*.m|*.mm|*.php|*.lua|*.pl|*.sql) ;;
    *) exit 0 ;;
esac

if head -n 5 -- "$path" | grep -q 'ABOUTME:'; then
    exit 0
fi

printf '%s has no ABOUTME header. Add a two-line ABOUTME comment at the top (after any shebang) describing what the file does.\n' "$path" >&2
exit 2
