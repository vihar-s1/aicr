#!/usr/bin/env bash
# relay.sh surfaces the cleanup reason on aborted/failed statuses only.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

drive_relay "$RELAY_FIXTURES/cleanup-aborted"
assert_eq "aborted: exit 0" 0 "$RC"
assert_log_contains "$LOG" 'CLEANUP_END dry-run aborted reason=protected_branch$'
assert_jq_eq "$OUT" '.cleanup.reason' protected_branch
assert_jq_eq "$OUT" '.cleanup.status' aborted
assert_jq_eq "$OUT" '.cleanup.mode' dry-run

drive_relay "$RELAY_FIXTURES/cleanup-failed"
assert_eq "failed: exit 0" 0 "$RC"
assert_log_contains "$LOG" 'CLEANUP_END apply failed reason=rebase_conflict$'
assert_jq_eq "$OUT" '.cleanup.reason' rebase_conflict
assert_jq_eq "$OUT" '.cleanup.status' failed
assert_jq_eq "$OUT" '.cleanup.mode' apply

drive_relay "$RELAY_FIXTURES/happy-path"
assert_log_contains "$LOG" 'CLEANUP_END dry-run planned$'
assert_log_lacks "$LOG" 'CLEANUP_END .*reason='
assert_jq_eq "$OUT" '.cleanup.reason' null
finish
