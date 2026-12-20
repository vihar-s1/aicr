#!/usr/bin/env bash
source "$(dirname "$0")/_lib.sh"
unset AICR_DIR
HOOK="$REPO_ROOT/templates/hooks/context-guard.sh"
export TMPDIR="$FIXTURES/tmp"
mkdir -p "$TMPDIR"
mkdir -p "$HOOK_CWD/.ai"
printf 'WARN_FILES=3\nMAX_FILES=5\n' > "$HOOK_CWD/.ai/config"

payload() {
  jq -nc --arg s "$1" '{session_id:$s,tool_name:"Read",tool_input:{file_path:"/x"}}'
}

read_silent() {  # <label> <session>
  run_hook "$HOOK" "$(payload "$2")"
  assert_eq "$1 rc" 0 "$HOOK_RC"
  assert_eq "$1 stderr" "" "$HOOK_ERR"
}

read_silent "below warn 1" A
read_silent "below warn 2" A

run_hook "$HOOK" "$(payload A)"
assert_eq "warn rc" 0 "$HOOK_RC"
assert_contains "warn count" "$HOOK_ERR" "3 files read"
assert_contains "warn budget" "$HOOK_ERR" "budget: 5"

read_silent "between warn and max" A

run_hook "$HOOK" "$(payload A)"
assert_eq "max rc" 0 "$HOOK_RC"
assert_contains "max compact" "$HOOK_ERR" "Run /compact"
assert_contains "max count" "$HOOK_ERR" "5 files read"

read_silent "above max 6" A
read_silent "above max 7" A

read_silent "session B" B
assert_eq "session B count" "1" "$(cat "$TMPDIR/aicr-reads-B")"
assert_eq "session A count" "7" "$(cat "$TMPDIR/aicr-reads-A")"

rm -f "$TMPDIR/aicr-reads-default"
run_hook "$HOOK" '{"tool_name":"Read"}'
assert_eq "missing session rc" 0 "$HOOK_RC"
assert_eq "missing session count" "1" "$(cat "$TMPDIR/aicr-reads-default")"

rm -f "$HOOK_CWD/.ai/config"
read_silent "missing config" C
exists=yes
[ ! -f "$TMPDIR/aicr-reads-C" ] && exists=no
assert_eq "missing config no state" "no" "$exists"

printf '# empty\n' > "$HOOK_CWD/.ai/config"
for _ in $(seq 1 14); do
  run_hook "$HOOK" "$(payload D)"
done
assert_eq "default pre-warn rc" 0 "$HOOK_RC"
assert_eq "default pre-warn stderr" "" "$HOOK_ERR"
run_hook "$HOOK" "$(payload D)"
assert_contains "default warn count" "$HOOK_ERR" "15 files read"
assert_contains "default warn budget" "$HOOK_ERR" "budget: 25"
read_silent "default after warn" D

# Invalid session_id: rejected at the input boundary, no state written.
TMPDIR_MAIN="$TMPDIR"
export TMPDIR="$FIXTURES/tmp-invalid"
mkdir -p "$TMPDIR"
printf '# empty\n' > "$HOOK_CWD/.ai/config"
reject_session() {  # <label> <session>
  run_hook "$HOOK" "$(payload "$2")"
  assert_eq "$1 rc" 1 "$HOOK_RC"
  assert_contains "$1 stderr" "$HOOK_ERR" "invalid session_id"
}
reject_session "traversal" "../../etc/passwd"
reject_session "metachar" "A;rm -rf /"
reject_session "multiline" $'ok\n../../x'
reject_session "empty" ""
state_files=$(find "$TMPDIR" -name 'aicr-reads-*' | wc -l | tr -d ' ')
assert_eq "invalid session no state files" "0" "$state_files"
export TMPDIR="$TMPDIR_MAIN"

# SessionStart branch: `source == "compact"` resets the counter; other values
# leave the tally alone so a plain startup/resume does not drop in-flight state.
session_start_payload() {  # <session> <source>
  jq -nc --arg s "$1" --arg src "$2" '{session_id:$s,source:$src}'
}
echo 42 > "$TMPDIR/aicr-reads-A"
run_hook "$HOOK" "$(session_start_payload A startup)"
assert_eq "startup rc" 0 "$HOOK_RC"
assert_eq "startup keeps counter" "42" "$(cat "$TMPDIR/aicr-reads-A")"
run_hook "$HOOK" "$(session_start_payload A resume)"
assert_eq "resume rc" 0 "$HOOK_RC"
assert_eq "resume keeps counter" "42" "$(cat "$TMPDIR/aicr-reads-A")"
run_hook "$HOOK" "$(session_start_payload A compact)"
assert_eq "compact rc" 0 "$HOOK_RC"
if [ -e "$TMPDIR/aicr-reads-A" ]; then
  assert_eq "compact removes counter" "removed" "present"
else
  assert_eq "compact removes counter" "removed" "removed"
fi

finish
