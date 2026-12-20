#!/usr/bin/env bash
# context-guard.sh — warn when a session reads more files than budgeted.
#
# Claude Code PostToolUse hook for Read. Counts reads per session and warns
# at WARN_FILES, then again at MAX_FILES. Limits come from .ai/config, so
# there is one place to change them.
#
# Never blocks: exits 0 on valid input, and exits 1 on an invalid session_id
# (non-blocking — Claude Code only treats exit 2 as blocking, see docs/hooks.md).
# It is a nudge to /compact, not a gate.

set -uo pipefail

AI_DIR="${AICR_DIR:-.ai}"
CONFIG="$AI_DIR/config"

[ -f "$CONFIG" ] || exit 0

# shellcheck disable=SC1090
WARN_FILES=15
MAX_FILES=25
source "$CONFIG"

payload=$(cat)

# Count per session, not globally — parallel sessions must not share a tally.
if command -v jq >/dev/null 2>&1; then
  session=$(printf '%s' "$payload" | jq -r '.session_id // "default"')
  source_kind=$(printf '%s' "$payload" | jq -r '.source // empty')
else
  session="default"
  source_kind=""
fi

case $session in
  ''|*[!A-Za-z0-9_-]*)
    printf '%s\n' '[aicr] context-guard: invalid session_id (allowed: A-Za-z0-9_-)' >&2
    exit 1
    ;;
esac

state="${TMPDIR:-/tmp}/aicr-reads-${session}"

# SessionStart branch: when Claude Code resumes a session after /compact, the
# PostToolUse counter above is stale (it survives in /tmp across the compact).
# Reset it so warnings fire against the post-compact context, not the old one.
# The `source` field is "startup" | "resume" | "compact" per Claude Code's
# SessionStart contract; only "compact" clears, so a normal startup/resume keeps
# any in-flight tally.
if [ -n "$source_kind" ]; then
  if [ "$source_kind" = "compact" ]; then
    rm -f "$state"
  fi
  exit 0
fi

count=$(cat "$state" 2>/dev/null || echo 0)
count=$((count + 1))
echo "$count" > "$state"

if [ "$count" -eq "$MAX_FILES" ]; then
  echo "[aicr] $count files read this session — budget is $MAX_FILES. Run /compact." >&2
elif [ "$count" -eq "$WARN_FILES" ]; then
  echo "[aicr] $count files read this session (budget: $MAX_FILES)." >&2
fi

exit 0
