#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
FAKE_HOME=$(mktemp -d)
trap 'rm -rf "$FAKE_HOME"' EXIT
export HOME="$FAKE_HOME"
unset CLAUDE_CONFIG_DIR

fail() { echo "FAIL $1"; exit 1; }

# (a) help documents the flag
"$ROOT/setup.sh" --help 2>&1 | grep -q -- '--target' || fail "a: --help lacks --target"

# (b) unknown value
D=$(mktemp -d)
ERR=$("$ROOT/setup.sh" --init "$D" --target bogus 2>&1 >/dev/null </dev/null); RC=$?
rm -rf "$D"
[ "$RC" = 1 ] || fail "b: rc=$RC"
grep -q 'unknown --target' <<<"$ERR" || fail "b: stderr lacks 'unknown --target'"

# (c) unimplemented targets
for t in dsh; do
  D=$(mktemp -d)
  ERR=$("$ROOT/setup.sh" --init "$D" --target "$t" 2>&1 >/dev/null </dev/null); RC=$?
  rm -rf "$D"
  [ "$RC" = 1 ] || fail "c($t): rc=$RC"
  grep -q 'not yet implemented' <<<"$ERR" || fail "c($t): stderr lacks 'not yet implemented'"
done

# (d) explicit claude
D=$(mktemp -d)
OUT=$("$ROOT/setup.sh" --init "$D" --target claude 2>/dev/null </dev/null); RC=$?
rm -rf "$D"
[ "$RC" = 0 ] || fail "d: rc=$RC"
grep -qF '[aicr] target=claude' <<<"$OUT" || fail "d: stdout lacks target=claude"

# (e) default
D=$(mktemp -d)
OUT=$("$ROOT/setup.sh" --init "$D" 2>/dev/null </dev/null); RC=$?
rm -rf "$D"
[ "$RC" = 0 ] || fail "e: rc=$RC"
grep -qF '[aicr] target=claude' <<<"$OUT" || fail "e: stdout lacks target=claude"

# (f) bare invocation: usage only, no target diagnostic
OUT=$("$ROOT/setup.sh" 2>/dev/null </dev/null); RC=$?
[ "$RC" = 0 ] || fail "f: rc=$RC"
grep -qF '[aicr] target=' <<<"$OUT" && fail "f: stdout has target diagnostic"

# (g) validation precedes MODE guard
ERR=$("$ROOT/setup.sh" --target bogus 2>&1 >/dev/null </dev/null); RC=$?
[ "$RC" = 1 ] || fail "g: rc=$RC"
grep -q 'unknown --target' <<<"$ERR" || fail "g: stderr lacks 'unknown --target'"

# (h) codex install: AGENTS.md symlink, no CLAUDE.md, no .claude/, idempotent
D=$(mktemp -d)
ERR=$("$ROOT/setup.sh" --init "$D" --target codex 2>&1 >/dev/null </dev/null); RC=$?
[ "$RC" = 0 ] || fail "h: rc=$RC"
OUT=$("$ROOT/setup.sh" --init "$D" --target codex 2>&1 </dev/null); RC=$?
[ "$RC" = 0 ] || fail "h: second run rc=$RC"
grep -qF '[aicr] target=codex' <<<"$OUT" || fail "h: output lacks target=codex"
[ -L "$D/AGENTS.md" ] || fail "h: AGENTS.md not a symlink"
[ "$(readlink "$D/AGENTS.md")" = ".ai/CLAUDE.md" ] || fail "h: AGENTS.md wrong target"
[ ! -e "$D/CLAUDE.md" ] && [ ! -L "$D/CLAUDE.md" ] || fail "h: CLAUDE.md exists"
[ ! -e "$D/.claude" ] || fail "h: .claude/ exists"
rm -rf "$D"

# (i) qwen install: QWEN.md symlink, no CLAUDE.md/AGENTS.md, no .claude/, idempotent
D=$(mktemp -d)
ERR=$("$ROOT/setup.sh" --init "$D" --target qwen 2>&1 >/dev/null </dev/null); RC=$?
[ "$RC" = 0 ] || fail "i: rc=$RC"
OUT=$("$ROOT/setup.sh" --init "$D" --target qwen 2>&1 </dev/null); RC=$?
[ "$RC" = 0 ] || fail "i: second run rc=$RC"
grep -qF '[aicr] target=qwen' <<<"$OUT" || fail "i: output lacks target=qwen"
[ -L "$D/QWEN.md" ] || fail "i: QWEN.md not a symlink"
[ "$(readlink "$D/QWEN.md")" = ".ai/CLAUDE.md" ] || fail "i: QWEN.md wrong target"
[ ! -e "$D/CLAUDE.md" ] && [ ! -L "$D/CLAUDE.md" ] || fail "i: CLAUDE.md exists"
[ ! -e "$D/AGENTS.md" ] && [ ! -L "$D/AGENTS.md" ] || fail "i: AGENTS.md exists"
[ ! -e "$D/.claude" ] || fail "i: .claude/ exists"
rm -rf "$D"

echo "tests/setup-target-flag: all assertions passed"
