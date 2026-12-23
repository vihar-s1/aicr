#!/usr/bin/env bash
# relay.sh stops on fatal_context and skips cleanup.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

drive_relay "$RELAY_FIXTURES/fatal-context"
assert_eq "exit 0" 0 "$RC"
assert_jq_eq "$OUT" '.stop_reason' fatal_context
assert_jq_eq "$OUT" '.cleanup.status' skipped
assert_jq_eq "$OUT" '.cleanup.reason' fatal_context
assert_log_contains "$LOG" 'STOP fatal_context'
assert_log_lacks "$LOG" 'CLEANUP_START'
finish
