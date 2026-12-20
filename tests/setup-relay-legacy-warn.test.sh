#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
FAKE_HOME=$(mktemp -d)
trap 'rm -rf "$FAKE_HOME"' EXIT

# Case 1: legacy file present → warning fires.
mkdir -p "$FAKE_HOME/.claude/agents"
echo "legacy stub" > "$FAKE_HOME/.claude/agents/relay-orchestrator-lite.md"
OUT1=$(HOME="$FAKE_HOME" "$ROOT/setup.sh" --relay "$ROOT" 2>&1); RC1=$?
[ "$RC1" = 0 ] || { echo "FAIL case1 rc=$RC1"; exit 1; }
echo "$OUT1" | grep -q 'warning: legacy relay-orchestrator-lite.md present' || { echo "FAIL case1 warning not found"; echo "$OUT1"; exit 1; }

# Case 2: no legacy file → warning silent.
rm -rf "$FAKE_HOME/.claude"
mkdir -p "$FAKE_HOME/.claude/agents"
OUT2=$(HOME="$FAKE_HOME" "$ROOT/setup.sh" --relay "$ROOT" 2>&1); RC2=$?
[ "$RC2" = 0 ] || { echo "FAIL case2 rc=$RC2"; exit 1; }
if echo "$OUT2" | grep -q 'warning: legacy relay-orchestrator-lite.md present'; then
  echo "FAIL case2 warning fired when it shouldn't"; echo "$OUT2"; exit 1
fi

echo "tests/setup-relay-legacy-warn: all assertions passed"
