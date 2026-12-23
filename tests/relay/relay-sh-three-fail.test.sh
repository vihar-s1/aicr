#!/usr/bin/env bash
# relay.sh stops after three consecutive failed committers.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

drive_relay "$RELAY_FIXTURES/three-fail"
assert_eq "exit 0" 0 "$RC"
assert_jq_eq "$OUT" '.stop_reason' three_failed_cycles
assert_jq_eq "$OUT" '.cycles_attempted' 3
assert_jq_eq "$OUT" '.cleanup.status' planned
assert_eq "ROLE_FAIL committer x3" 3 "$(grep -c 'ROLE_FAIL committer' "$LOG")"
assert_log_contains "$LOG" 'c3 STOP three_failed_cycles'
finish
