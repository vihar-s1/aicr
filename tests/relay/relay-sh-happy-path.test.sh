#!/usr/bin/env bash
# relay.sh drives the happy-path fixtures: one shipped cycle, then planner_done.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

drive_relay "$RELAY_FIXTURES/happy-path"
assert_eq "exit 0" 0 "$RC"
assert_jq_eq "$OUT" '.stop_reason' planner_done
assert_jq_eq "$OUT" '.cycles_attempted' 2
assert_jq_eq "$OUT" '.cleanup.status' planned
assert_log_contains "$LOG" 'c1 CYCLE_START'
assert_log_contains "$LOG" 'c2 ROLE_END planner'
assert_log_contains "$LOG" 'STOP planner_done'
assert_log_contains "$LOG" 'CLEANUP_END dry-run planned'
assert_log_lacks "$LOG" 'ROLE_ROUTE'

# Resume: a second run continues numbering after the last CYCLE_START (c3).
run env RELAY_MOCK_DIR="$RELAY_FIXTURES/happy-path" bash "$RELAY_SH" "$PROJ/project.md"
assert_eq "resume fails on missing c3 fixture" 10 "$RC"
assert_log_contains "$LOG" 'c3 CYCLE_START'
finish
