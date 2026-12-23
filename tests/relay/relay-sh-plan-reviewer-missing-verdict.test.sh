#!/usr/bin/env bash
# relay.sh fails fast (exit 13) when the plan_reviewer JSON lacks .verdict.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

drive_relay "$RELAY_FIXTURES/plan-reviewer-missing-verdict"
assert_eq "exit 13" 13 "$RC"
assert_log_contains "$LOG" 'ROLE_FAIL plan_reviewer missing_verdict$'
assert_log_contains "$LOG" 'CYCLE_END failed$'
assert_eq "OUT empty" "" "$OUT"
finish
