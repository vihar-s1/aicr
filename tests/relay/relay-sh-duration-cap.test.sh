#!/usr/bin/env bash
# relay.sh pre-dispatch guard stops the run when the (fake) clock jumps far ahead.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

scen="$FIXTURES/dc"
mkdir -p "$scen"
cp -R "$RELAY_FIXTURES/happy-path/c1" "$scen/c1"
cp "$RELAY_FIXTURES/happy-path/c2/cleanup.json" "$scen/c1/cleanup.json"

PROJ="$(mktemp -d "$FIXTURES/proj.XXXXXX")"
make_tmp_project_md "$PROJ"
LOG="$PROJ/.ai/relay/run.log"
run env RELAY_MOCK_DIR="$scen" RELAY_FAKE_NOW="$(( $(date -u +%s) + 100000 ))" \
  bash "$RELAY_SH" --project "$PROJ/project.md"
assert_eq "exit 0" 0 "$RC"
assert_jq_eq "$OUT" '.stop_reason' duration_cap
assert_jq_eq "$OUT" '.cycles_attempted' 1
assert_jq_eq "$OUT" '.cleanup.status' planned
assert_log_contains "$LOG" 'STOP duration_cap'
assert_log_contains "$LOG" 'ABORTED duration_cap elapsed_min='

# RELAY_FAKE_NOW without RELAY_MOCK_DIR is ignored: real path, exit 7.
PROJ2="$(mktemp -d "$FIXTURES/proj.XXXXXX")"
make_tmp_project_md "$PROJ2"
OUT="$(env -u RELAY_MOCK_DIR RELAY_FAKE_NOW=9999999999 bash "$RELAY_SH" --project "$PROJ2/project.md" 2>&1)"; RC=$?
assert_eq "no mock dir exit 7" 7 "$RC"
case "$OUT" in *"not implemented in Phase (a)"*) m=yes ;; *) m=no ;; esac
assert_eq "not-implemented message" yes "$m"
finish
