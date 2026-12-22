#!/usr/bin/env bash
# Asserts the relay post-run cleanup wiring ships in the orchestrator, role skill, and project template.
set -u
cd "$(dirname "$0")/../.." || exit 1
orch=templates/relay/agents/orchestrator.md
skill=templates/relay/skills/role-relay-cleanup/SKILL.md
proj=templates/relay/project.md.template
rc=0
fail() { echo "FAIL: $1"; rc=1; }

grep -q '^## Post-cleanup pass' "$orch" || fail "orchestrator missing '## Post-cleanup pass' section"
grep -q '"cleanup"' "$orch" || fail "orchestrator missing \"cleanup\" field in final JSON"
[ -s "$skill" ] || fail "missing or empty $skill"
grep -q '<cleanup_mode>' "$proj" || fail "project.md.template missing <cleanup_mode> key"

[ "$rc" = 0 ] && echo "relay post-run cleanup wiring: all assertions passed"
exit "$rc"
