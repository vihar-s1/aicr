#!/usr/bin/env bash
# Asserts the relay orchestrator template is rewired to route-tier.sh and the 6 role skills ship model-neutral.
set -u
cd "$(dirname "$0")/../.." || exit 1
f=templates/relay/agents/orchestrator.md
rc=0
fail() { echo "FAIL: $1"; rc=1; }

[ "$(grep -c __RELAY_ORCHESTRATOR_MODEL__ "$f")" = 1 ] || fail "placeholder count != 1"
if awk 'BEGIN{c=0} /^---$/ && c<2 {c++; next} c>=2' "$f" | grep -Eqi '\b(opus|sonnet|haiku)\b'; then fail "hardcoded model name in body"; fi
grep -q PLANNER_ROUTE "$f" && fail "PLANNER_ROUTE present"
grep -Eq -- '--role (plan-reviewer|code-reviewer)' "$f" && fail "hyphenated role name"
[ "$(grep -Ec 'role (plan_reviewer|code_reviewer)' "$f")" -ge 2 ] || fail "underscore role names <2 matches"
grep -q 'pass the literal resolved' "$f" || fail "literal-resolved phrase missing"
grep -q -- '--strict' "$f" || fail "--strict flag missing"

for role in code-reviewer coder committer plan-reviewer planner qa; do
  d="templates/relay/skills/role-$role"
  s="$d/SKILL.md"
  [ -d "$d" ] || { fail "missing dir $d"; continue; }
  [ -f "$s" ] || { fail "missing $s"; continue; }
  [ -s "$s" ] || fail "empty $s"
  if grep -Eqi '\b(opus|sonnet|haiku)\b' "$s"; then fail "hardcoded model name in $s"; fi
done

bash tests/relay/relay-sh-happy-path.test.sh || rc=1
bash tests/relay/relay-sh-three-fail.test.sh || rc=1
bash tests/relay/relay-sh-fatal-context.test.sh || rc=1
bash tests/relay/relay-sh-duration-cap.test.sh || rc=1
bash tests/relay/relay-sh-divergence.test.sh || rc=1
bash tests/relay/driver-select.test.sh || rc=1
bash tests/relay/relay-sh-input-validation.test.sh || rc=1
bash tests/relay/relay-sh-cleanup-status.test.sh || rc=1
bash tests/relay/relay-sh-cleanup-no-status.test.sh || rc=1
bash tests/relay/relay-sh-planner-missing-both.test.sh || rc=1
bash tests/relay/relay-sh-plan-reviewer-missing-verdict.test.sh || rc=1
bash tests/relay/relay-sh-code-reviewer-missing-verdict.test.sh || rc=1
bash tests/relay/relay-sh-qa-missing-status.test.sh || rc=1
bash tests/relay/relay-sh-committer-missing-status.test.sh || rc=1
bash tests/relay/relay-sh-cycle-cap.test.sh || rc=1

[ "$rc" = 0 ] && echo "relay template (orchestrator + role skills): all assertions passed"
exit "$rc"
