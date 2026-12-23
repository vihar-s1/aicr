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

# (j) dsh install: AGENTS.md symlink (same name as codex, intentional), no CLAUDE.md/QWEN.md/DSH.md, no .claude/, idempotent
D=$(mktemp -d)
ERR=$("$ROOT/setup.sh" --init "$D" --target dsh 2>&1 >/dev/null </dev/null); RC=$?
[ "$RC" = 0 ] || fail "j: rc=$RC"
OUT=$("$ROOT/setup.sh" --init "$D" --target dsh 2>&1 </dev/null); RC=$?
[ "$RC" = 0 ] || fail "j: second run rc=$RC"
grep -qF '[aicr] target=dsh' <<<"$OUT" || fail "j: output lacks target=dsh"
[ -L "$D/AGENTS.md" ] || fail "j: AGENTS.md not a symlink"
[ "$(readlink "$D/AGENTS.md")" = ".ai/CLAUDE.md" ] || fail "j: AGENTS.md wrong target"
[ ! -e "$D/CLAUDE.md" ] && [ ! -L "$D/CLAUDE.md" ] || fail "j: CLAUDE.md exists"
[ ! -e "$D/DSH.md" ] && [ ! -L "$D/DSH.md" ] || fail "j: DSH.md exists"
[ ! -e "$D/QWEN.md" ] && [ ! -L "$D/QWEN.md" ] || fail "j: QWEN.md exists"
[ ! -e "$D/.claude" ] || fail "j: .claude/ exists"
rm -rf "$D"

# (k) dangling symlink repaired with backup
D=$(mktemp -d)
ln -s does/not/exist "$D/CLAUDE.md"
"$ROOT/setup.sh" --init "$D" --target claude >/dev/null 2>&1 </dev/null; RC=$?
[ "$RC" = 0 ] || fail "k: rc=$RC"
[ -L "$D/CLAUDE.md" ] && [ "$(readlink "$D/CLAUDE.md")" = ".ai/CLAUDE.md" ] || fail "k: CLAUDE.md not repaired"
ls "$D"/CLAUDE.md.bak.* >/dev/null 2>&1 || fail "k: no backup"
rm -rf "$D"

# (l) cross-target switch keeps old link, notes it
D=$(mktemp -d)
"$ROOT/setup.sh" --init "$D" --target claude >/dev/null 2>&1 </dev/null
OUT=$("$ROOT/setup.sh" --init "$D" --target codex 2>&1 </dev/null); RC=$?
[ "$RC" = 0 ] || fail "l: rc=$RC"
[ "$(readlink "$D/AGENTS.md")" = ".ai/CLAUDE.md" ] || fail "l: AGENTS.md wrong"
[ "$(readlink "$D/CLAUDE.md")" = ".ai/CLAUDE.md" ] || fail "l: CLAUDE.md gone"
grep -qF "CLAUDE.md still points at .ai/CLAUDE.md from a prior --target" <<<"$OUT" || fail "l: no sibling note"
rm -rf "$D"

# (m) same-target re-run: no backup, says leaving it
D=$(mktemp -d)
"$ROOT/setup.sh" --init "$D" --target codex >/dev/null 2>&1 </dev/null
OUT=$("$ROOT/setup.sh" --init "$D" --target codex 2>&1 </dev/null); RC=$?
[ "$RC" = 0 ] || fail "m: rc=$RC"
ls "$D"/AGENTS.md.bak.* >/dev/null 2>&1 && fail "m: backup created"
grep -qF "leaving it" <<<"$OUT" || fail "m: no leaving-it msg"
rm -rf "$D"

# (n) live symlink elsewhere: user wins
D=$(mktemp -d)
E=$(mktemp)
ln -s "$E" "$D/CLAUDE.md"
"$ROOT/setup.sh" --init "$D" --target claude >/dev/null 2>&1 </dev/null; RC=$?
[ "$RC" = 0 ] || fail "n: rc=$RC"
[ "$(readlink "$D/CLAUDE.md")" = "$E" ] || fail "n: symlink changed"
ls "$D"/CLAUDE.md.bak.* >/dev/null 2>&1 && fail "n: backup created"
rm -rf "$D" "$E"

echo "tests/setup-target-flag: all assertions passed"
