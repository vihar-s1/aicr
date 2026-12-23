#!/usr/bin/env bash
# Guards drift: stop reasons and caps named in orchestrator.md must exist in relay.sh.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

orch=templates/relay/agents/orchestrator.md
for lit in planner_done duration_cap three_failed_cycles fatal_context 85 90; do
  if grep -q -- "$lit" "$orch"; then in_orch=yes; else in_orch=no; fi
  if grep -q -- "$lit" "$RELAY_SH"; then in_sh=yes; else in_sh=no; fi
  assert_eq "orchestrator.md has $lit" yes "$in_orch"
  assert_eq "relay.sh has $lit" yes "$in_sh"
done
finish
