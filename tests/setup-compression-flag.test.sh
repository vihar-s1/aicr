#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
FAKE_HOME=$(mktemp -d)
STUBS=$(mktemp -d)
trap 'rm -rf "$FAKE_HOME" "$STUBS"' EXIT
export HOME="$FAKE_HOME"
unset CLAUDE_CONFIG_DIR

fail() { echo "FAIL $1"; exit 1; }

# Stubs so --tools never installs anything or touches the network.
for c in rtk headroom codebase-memory-mcp; do
  printf '#!/bin/sh\nexit 0\n' > "$STUBS/$c"; chmod +x "$STUBS/$c"
done
mkdir -p "$HOME/.claude/skills"
: > "$HOME/.claude/skills/caveman.md"
echo '{"hooks":{"PreToolUse":[{"hooks":[{"type":"command","command":"rtk hook"}]}]}}' > "$HOME/.claude/settings.json"
run() { PATH="$STUBS:$PATH" "$ROOT/setup.sh" "$@" --yes </dev/null; }

# (a) help documents the flag
"$ROOT/setup.sh" --help 2>&1 | grep -q -- '--compression' || fail "a: --help lacks --compression"

# (b) bad value
ERR=$(run --tools --compression bogus 2>&1 >/dev/null); RC=$?
[ "$RC" = 1 ] || fail "b: rc=$RC"
grep -q bogus <<<"$ERR" || fail "b: stderr lacks bogus"

# (c) missing value
ERR=$("$ROOT/setup.sh" --tools --compression 2>&1 >/dev/null); RC=$?
[ "$RC" = 1 ] || fail "c: rc=$RC"
grep -qi 'requires a value' <<<"$ERR" || fail "c: stderr lacks 'requires a value'"

# (f) next flag must not be eaten as the value
ERR=$("$ROOT/setup.sh" --tools --compression --yes 2>&1 >/dev/null); RC=$?
[ "$RC" = 1 ] || fail "f: rc=$RC"
grep -qi 'requires a value' <<<"$ERR" || fail "f: stderr lacks 'requires a value'"

# (d) --no-headroom alone: deprecation, Headroom skipped, RTK not skipped
ERR=$(run --tools --no-headroom 2>&1 >/dev/null)
grep -q 'deprecated' <<<"$ERR" || fail "d: no deprecation hint"
OUT=$(run --tools --no-headroom 2>/dev/null)
grep -q 'Headroom skipped' <<<"$OUT" || fail "d: Headroom not skipped"
grep -q 'RTK skipped' <<<"$OUT" && fail "d: RTK wrongly skipped"

# explicit --compression wins over --no-headroom
OUT=$(run --tools --no-headroom --compression both 2>/dev/null)
grep -q 'Headroom skipped' <<<"$OUT" && fail "d2: Headroom skipped despite both"

# (e) rtk / none / headroom
OUT=$(run --tools --compression rtk 2>&1)
grep -q 'Headroom skipped (--compression=rtk)' <<<"$OUT" || fail "e: rtk missing Headroom skip"
grep -q 'RTK skipped' <<<"$OUT" && fail "e: rtk skipped RTK"
OUT=$(run --tools --compression none 2>&1)
grep -q 'Headroom skipped (--compression=none)' <<<"$OUT" || fail "e: none missing Headroom skip"
grep -q 'RTK skipped (--compression=none)' <<<"$OUT" || fail "e: none missing RTK skip"
OUT=$(run --tools --compression headroom 2>&1)
grep -q 'RTK skipped (--compression=headroom)' <<<"$OUT" || fail "e: headroom missing RTK skip"
grep -q 'Headroom skipped' <<<"$OUT" && fail "e: headroom skipped Headroom"

echo "tests/setup-compression-flag: all assertions passed"
