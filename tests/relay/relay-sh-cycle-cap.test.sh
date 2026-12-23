#!/usr/bin/env bash
# relay.sh pre-dispatch guard aborts a cycle at the 85-min cycle cap (before the run cap); three such cycles stop the run.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

scen="$FIXTURES/cc"
rm -rf "$scen"
mkdir -p "$scen/c1" "$scen/c2" "$scen/c3"
for c in c1 c2 c3; do cp "$RELAY_FIXTURES/happy-path/c1/planner.json" "$scen/$c/"; done
cp "$RELAY_FIXTURES/happy-path/c2/cleanup.json" "$scen/c3/"

PROJ="$(mktemp -d "$FIXTURES/proj.XXXXXX")"
make_tmp_project_md "$PROJ"
LOG="$PROJ/.ai/relay/run.log"

# fake now = real + 5500s (~91 min): over the 85-min cycle cap, under the 2h run cap.
FAKE_NOW=$(( $(date -u +%s) + 5500 ))
run env RELAY_MOCK_DIR="$scen" RELAY_FAKE_NOW="$FAKE_NOW" \
  bash "$RELAY_SH" --hours 2 --project "$PROJ/project.md"

assert_eq "exit 0" 0 "$RC"
assert_jq_eq "$OUT" '.stop_reason' three_failed_cycles
assert_jq_eq "$OUT" '.cycles_attempted' 3
assert_jq_eq "$OUT" '.cleanup.status' planned
assert_log_contains "$LOG" 'ABORTED cycle_cap_predispatch 85min elapsed_min=[0-9]+'
assert_log_lacks "$LOG" 'ABORTED duration_cap'
assert_log_lacks "$LOG" 'ROLE_START plan_reviewer'
finish
