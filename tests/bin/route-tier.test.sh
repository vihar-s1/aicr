#!/usr/bin/env bash
# Tests for templates/bin/route-tier.sh (--role / --profile resolver).
cd "$(dirname "$0")/../.." || exit 1
. tests/bin/_lib.sh
RT=templates/bin/route-tier.sh

base='MODEL_FAST=haiku
MODEL_BALANCED=sonnet
MODEL_DEEP=opus
EFFORT_FAST=low
EFFORT_BALANCED=medium
EFFORT_DEEP=high
EFFORT_DEFAULT=medium
ROUTE_FAST=search,grep
ROUTE_BALANCED=fix,add
ROUTE_DEEP=review,migrate'
relay='RELAY_PLANNER=AUTO
RELAY_CODER=BALANCED
RELAY_QA=FAST
RELAY_LITE_PLANNER=BALANCED
RELAY_LITE_CODER=FAST'

CFG="$FIXTURES/config";       printf '%s\n%s\n' "$base" "$relay" > "$CFG"
BARE="$FIXTURES/bare";        printf '%s\n' "$base" > "$BARE"
OVER="$FIXTURES/overlay";     printf '%s\nRELAY_PLANNER=DEEP\nRELAY_LITE_PLANNER=AUTO\n' "$base" > "$OVER"
BAD="$FIXTURES/bad";          printf '%s\nRELAY_CODER=HUGE\n' "$base" > "$BAD"

t() { # name cfg expected_rc expected_out args...
  local name=$1 cfg=$2 erc=$3 eout=$4; shift 4
  run bash "$RT" --config "$cfg" "$@"
  assert_eq "$name (rc)" "$erc" "$RC"
  if [ -z "$eout" ]; then
    assert_eq "$name (out)" "" "$OUT"
  else
    case "$OUT" in *"$eout"*) assert_eq "$name (out)" x x ;; *) assert_eq "$name (out)" "$eout" "$OUT" ;; esac
  fi
}

t "1 coder standard"            "$CFG" 0 BALANCED --tier --role CODER --profile standard
t "2 coder lite overlay"        "$CFG" 0 FAST     --tier --role CODER --profile lite
t "3 qa lite inherits"          "$CFG" 0 FAST     --tier --role QA --profile lite
t "4 planner AUTO keyword"      "$CFG" 0 DEEP     --tier --role PLANNER review migration
# DEFAULT_TIER is unset in the fixture, so the no-match path yields BALANCED.
t "5 planner AUTO no args"      "$CFG" 0 BALANCED --tier --role PLANNER
t "6 planner lite overrides AUTO" "$CFG" 0 BALANCED --tier --role PLANNER --profile lite review
t "7 lite AUTO beats std DEEP"  "$OVER" 0 FAST    --tier --role PLANNER --profile lite search files
t "7b lite AUTO no args"        "$OVER" 0 BALANCED --tier --role PLANNER --profile lite
t "8 bogus role"                "$CFG" 5 ""       --tier --role BOGUS
t "9 bogus profile"             "$CFG" 6 ""       --tier --role CODER --profile wild
t "10 default profile"          "$CFG" 0 BALANCED --tier --role CODER
t "10b lowercase role"          "$CFG" 0 BALANCED --tier --role coder
t "11 strict AUTO no args"      "$CFG" 4 ""       --strict --tier --role PLANNER
t "12 strict AUTO match"        "$CFG" 0 DEEP     --strict --tier --role PLANNER review
t "13 strict AUTO no match"     "$CFG" 4 ""       --strict --tier --role PLANNER hello
t "14 strict fixed role"        "$CFG" 0 BALANCED --strict --tier --role CODER
t "15 classic routing"          "$CFG" 0 "DEEP opus high" "migrate the db"
t "16 no RELAY keys"            "$BARE" 0 BALANCED --tier --role CODER
t "17 reversed order"           "$CFG" 0 haiku    --model --profile lite --role CODER
t "18 garbage tier"             "$BAD" 7 ""       --tier --role CODER
t "19 missing role value"       "$CFG" 2 ""       --role
t "20 role value is flag"       "$CFG" 2 ""       --role --tier
t "21 missing config"           "$FIXTURES/none" 3 "" --role CODER

ERR=$(bash "$RT" --config 2>&1 >/dev/null); RC=$?
assert_eq "22 bare --config (rc)" 2 "$RC"
case "$ERR" in *"--config needs a value"*) assert_eq "22 bare --config (err)" x x ;; *) assert_eq "22 bare --config (err)" "--config needs a value" "$ERR" ;; esac

run diff templates/bin/route-tier.sh .ai/bin/route-tier.sh
assert_eq "template and .ai copy identical" 0 "$RC"

finish
