#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
FAKE_HOME1=$(mktemp -d)
FAKE_HOME2=$(mktemp -d)
CC_PARENT=$(mktemp -d)
FAKE_CC="$CC_PARENT/custom"
trap 'rm -rf "$FAKE_HOME1" "$FAKE_HOME2" "$CC_PARENT"' EXIT

# Case 1: default → installs under $HOME/.claude.
env -u CLAUDE_CONFIG_DIR HOME="$FAKE_HOME1" "$ROOT/setup.sh" --relay "$ROOT" >/dev/null 2>&1; RC1=$?
[ "$RC1" = 0 ] || { echo "FAIL case1 rc=$RC1"; exit 1; }
[ -f "$FAKE_HOME1/.claude/agents/relay-orchestrator.md" ] || { echo "FAIL case1 orchestrator missing"; exit 1; }
[ -f "$FAKE_HOME1/.claude/skills/role-planner/SKILL.md" ] || { echo "FAIL case1 planner skill missing"; exit 1; }

# Case 2: CLAUDE_CONFIG_DIR override honored; $HOME/.claude untouched.
HOME="$FAKE_HOME2" CLAUDE_CONFIG_DIR="$FAKE_CC" "$ROOT/setup.sh" --relay "$ROOT" >/dev/null 2>&1; RC2=$?
[ "$RC2" = 0 ] || { echo "FAIL case2 rc=$RC2"; exit 1; }
[ -f "$FAKE_CC/agents/relay-orchestrator.md" ] || { echo "FAIL case2 orchestrator missing in override"; exit 1; }
[ -f "$FAKE_CC/skills/role-planner/SKILL.md" ] || { echo "FAIL case2 planner skill missing in override"; exit 1; }
[ ! -e "$FAKE_HOME2/.claude/agents" ] || { echo "FAIL case2 HOME/.claude/agents created"; exit 1; }
[ ! -e "$FAKE_HOME2/.claude/skills" ] || { echo "FAIL case2 HOME/.claude/skills created"; exit 1; }

echo "tests/setup-relay-claude-config-dir: all assertions passed"
