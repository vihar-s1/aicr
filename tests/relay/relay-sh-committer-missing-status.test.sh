#!/usr/bin/env bash
# relay.sh fails fast (exit 16) when the committer JSON lacks .status.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

drive_relay "$RELAY_FIXTURES/committer-missing-status"
assert_eq "exit 16" 16 "$RC"
assert_log_contains "$LOG" 'ROLE_FAIL committer missing_status$'
assert_log_contains "$LOG" 'CYCLE_END failed$'
assert_eq "OUT empty" "" "$OUT"
finish
