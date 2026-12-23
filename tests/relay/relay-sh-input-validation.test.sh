#!/usr/bin/env bash
# relay.sh rejects bad --hours and RELAY_FAKE_NOW with the validator's own message (valid project.md every time).
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/relay/_lib.sh

PROJ="$(mktemp -d "$FIXTURES/proj.XXXXXX")"
make_tmp_project_md "$PROJ"
PMD="$PROJ/project.md"

# check <name> <expected_rc> <stderr_substring> <env...> -- <relay args...>
check() {
  local name="$1" erc="$2" sub="$3"; shift 3
  local envs=()
  while [ "$1" != "--" ]; do envs+=("$1"); shift; done
  shift
  ERR="$(env -u RELAY_MOCK_DIR -u RELAY_FAKE_NOW "${envs[@]+"${envs[@]}"}" bash "$RELAY_SH" --project "$PMD" "$@" 2>&1 >/dev/null)"; RC=$?
  assert_eq "$name rc" "$erc" "$RC"
  case "$ERR" in *"$sub"*) m=yes ;; *) m=no ;; esac
  assert_eq "$name stderr has '$sub'" yes "$m"
}

H='--hours must be a positive number'
check "hours abc" 2 "$H" -- --hours abc
check "hours 0" 2 "$H" -- --hours 0
check "hours 0.0" 2 "$H" -- --hours 0.0
check "hours empty" 2 "$H" -- --hours ''
check "hours -5" 2 "$H" -- --hours -5
check "hours .5" 2 "$H" -- --hours .5
check "hours 5." 2 "$H" -- --hours 5.
check "hours 169" 2 "$H" -- --hours 169
check "hours 1000" 2 "$H" -- --hours 1000
check "hours 168.0001" 2 "$H" -- --hours 168.0001
check "hours 99999999999999999999" 2 "$H" -- --hours 99999999999999999999

# valid hours: passes validator, then hits exit 7 (no mock dir)
check "hours 1.5 valid" 7 "not implemented" -- --hours 1.5
check "hours 168 valid" 7 "not implemented" -- --hours 168
check "hours 168.0 valid" 7 "not implemented" -- --hours 168.0
case "$ERR" in *"--hours must be"*) m=yes ;; *) m=no ;; esac
assert_eq "hours 1.5 no hours error" no "$m"

check "fake_now bad + mock" 2 "RELAY_FAKE_NOW" RELAY_FAKE_NOW=bad "RELAY_MOCK_DIR=$FIXTURES" --
check "fake_now bad no mock" 2 "RELAY_FAKE_NOW" RELAY_FAKE_NOW=bad --
check "fake_now 12.5" 2 "RELAY_FAKE_NOW" RELAY_FAKE_NOW=12.5 --
check "fake_now ' 123'" 2 "RELAY_FAKE_NOW" "RELAY_FAKE_NOW= 123" --
check "fake_now newline" 2 "RELAY_FAKE_NOW" "RELAY_FAKE_NOW=$(printf '12\nabc')" --

# fake_now validated before project load: bad project must not mask it
ERR="$(env -u RELAY_MOCK_DIR RELAY_FAKE_NOW=bad bash "$RELAY_SH" --project "$FIXTURES/nope.md" 2>&1 >/dev/null)"; RC=$?
assert_eq "fake_now before load_project rc" 2 "$RC"
case "$ERR" in *RELAY_FAKE_NOW*) m=yes ;; *) m=no ;; esac
assert_eq "fake_now not masked" yes "$m"
finish
