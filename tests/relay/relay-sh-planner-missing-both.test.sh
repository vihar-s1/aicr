#!/usr/bin/env bash
# relay.sh fails fast (exit 12) when the planner JSON has neither planner_done nor a feature.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

drive_relay "$RELAY_FIXTURES/planner-missing-both"
assert_eq "exit 12" 12 "$RC"
assert_log_contains "$LOG" 'ROLE_FAIL planner missing_plan_fields$'
assert_log_contains "$LOG" 'CYCLE_END failed$'
assert_eq "OUT empty" "" "$OUT"
finish
