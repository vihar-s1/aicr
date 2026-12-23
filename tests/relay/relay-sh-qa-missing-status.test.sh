#!/usr/bin/env bash
# relay.sh fails fast (exit 15) when the qa JSON lacks .status.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

drive_relay "$RELAY_FIXTURES/qa-missing-status"
assert_eq "exit 15" 15 "$RC"
assert_log_contains "$LOG" 'ROLE_FAIL qa missing_status$'
assert_log_contains "$LOG" 'CYCLE_END failed$'
assert_eq "OUT empty" "" "$OUT"
finish
