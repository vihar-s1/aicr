#!/usr/bin/env bash
# Tests for templates/bin/jq-merge.sh (deep JSON merge helper).
cd "$(dirname "$0")/../.." || exit 1
. tests/bin/_lib.sh
JM=templates/bin/jq-merge.sh

if ! command -v jq >/dev/null 2>&1; then
  printf 'SKIP jq not installed\n'
  exit 0
fi

mk() { printf '%s\n' "$2" > "$FIXTURES/$1"; }
val() { jq -c . "$FIXTURES/$1"; }

mk t1 '{"a":1,"b":2}'; mk s1 '{"b":3,"c":4}'
run bash "$JM" --target "$FIXTURES/t1" --source "$FIXTURES/s1"
assert_eq "1 shallow (rc)" 0 "$RC"
assert_eq "1 shallow (out)" '{"a":1,"b":3,"c":4}' "$(val t1)"

mk t2 '{"o":{"x":1,"y":{"p":1}}}'; mk s2 '{"o":{"y":{"q":2},"z":3}}'
run bash "$JM" --target "$FIXTURES/t2" --source "$FIXTURES/s2"
assert_eq "2 deep" '{"o":{"x":1,"y":{"p":1,"q":2},"z":3}}' "$(val t2)"

mk t3 '{"l":[1,2,3],"k":1}'; mk s3 '{"l":[9]}'
run bash "$JM" --target "$FIXTURES/t3" --source "$FIXTURES/s3"
assert_eq "3 array replaced" '{"l":[9],"k":1}' "$(val t3)"

cp "$FIXTURES/t2" "$FIXTURES/t4"
bash "$JM" --target "$FIXTURES/t4" --source "$FIXTURES/s1" 2>/dev/null
cp "$FIXTURES/t4" "$FIXTURES/t4.first"
bash "$JM" --target "$FIXTURES/t4" --source "$FIXTURES/s1" 2>/dev/null
cmp -s "$FIXTURES/t4" "$FIXTURES/t4.first"
assert_eq "4 idempotent" 0 "$?"

mk t5 '{"a":1}'; mk s5 '{"b":2}'
run bash "$JM" --target "$FIXTURES/t5" --source "$FIXTURES/s5" --check
assert_eq "5 check pending (rc)" 1 "$RC"
assert_eq "5 check no write" '{"a":1}' "$(val t5)"
bash "$JM" --target "$FIXTURES/t5" --source "$FIXTURES/s5" 2>/dev/null
run bash "$JM" --target "$FIXTURES/t5" --source "$FIXTURES/s5" --check
assert_eq "5 check in sync (rc)" 0 "$RC"

run bash "$JM" --target "$FIXTURES/sub/new.json" --source "$FIXTURES/s5"
assert_eq "6 absent target (rc)" 0 "$RC"
assert_eq "6 absent target (out)" '{"b":2}' "$(val sub/new.json)"
printf '{"b":2}' | bash "$JM" --target "$FIXTURES/stdin.json" 2>/dev/null
assert_eq "6 stdin source" '{"b":2}' "$(val stdin.json)"

mk s7 '[1,2]'
run bash "$JM" --target "$FIXTURES/t5" --source "$FIXTURES/s7"
assert_eq "7 non-object source" 4 "$RC"

mk s8 '{bad'
run bash "$JM" --target "$FIXTURES/t5" --source "$FIXTURES/s8"
assert_eq "8 invalid JSON source" 4 "$RC"

run bash "$JM" --target "$FIXTURES/t5" --bogus
assert_eq "9 unknown flag" 64 "$RC"

run bash "$JM" --target "$FIXTURES/t5" --source "$FIXTURES/nope"
assert_eq "extra missing source" 2 "$RC"

finish
