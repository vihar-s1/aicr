#!/usr/bin/env bash
# relay.sh fails fast (exit 11) when the cleanup role JSON lacks .status.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

drive_relay "$RELAY_FIXTURES/cleanup-no-status"
assert_eq "missing-status exit 11" 11 "$RC"
assert_log_contains "$LOG" 'CYCLE_END shipped'
assert_log_contains "$LOG" 'CLEANUP_END dry-run failed reason=missing_status$'
assert_eq "OUT empty on die" "" "$OUT"
finish
