#!/usr/bin/env bash
# relay.sh fails fast (exit 14) when the code_reviewer JSON lacks .verdict.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

drive_relay "$RELAY_FIXTURES/code-reviewer-missing-verdict"
assert_eq "exit 14" 14 "$RC"
assert_log_contains "$LOG" 'ROLE_FAIL code_reviewer missing_verdict$'
assert_log_contains "$LOG" 'CYCLE_END failed$'
assert_eq "OUT empty" "" "$OUT"
finish
