#!/usr/bin/env bash
# Guards drift: stop reasons and caps named in orchestrator.md must exist in relay.sh.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

sh_file=templates/relay/bin/relay.sh
orch=templates/relay/agents/orchestrator.md

for lit in planner_done duration_cap three_failed_cycles fatal_context; do
  n=$(grep -c -- "$lit" "$sh_file" || true)
  [ "$n" -ge 2 ] && ok=yes || ok=no
  assert_eq "$lit count in relay.sh >= 2" yes "$ok"
  n=$(grep -c -- "$lit" "$orch" || true)
  [ "$n" -ge 2 ] && ok=yes || ok=no
  assert_eq "$lit count in orchestrator.md >= 2" yes "$ok"
done

grep -qF 'CYCLE_CAP_MIN=85' "$sh_file" && ok=yes || ok=no
assert_eq "relay.sh pins CYCLE_CAP_MIN=85" yes "$ok"

grep -Eq 'elapsed_min[^0-9]*85|85[^0-9]*elapsed_min' "$orch" && ok=yes || ok=no
assert_eq "orchestrator.md pins elapsed_min 85" yes "$ok"

grep -qF '90-min' "$orch" && ok=yes || ok=no
assert_eq "orchestrator.md names 90-min cap" yes "$ok"

finish
