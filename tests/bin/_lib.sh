# Generic test helpers: source this, call assert_eq, then finish.
PASS=0; FAIL=0
FIXTURES=$(mktemp -d)
trap 'rm -rf "$FIXTURES"' EXIT

assert_eq() { # name expected actual
  if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"
  else FAIL=$((FAIL + 1)); printf 'FAIL %s\n     expected: %s\n     actual:   %s\n' "$1" "$2" "$3"; fi
}

# run <cmd...>: sets OUT (stdout) and RC (exit code).
run() { OUT=$("$@" 2>/dev/null); RC=$?; }

finish() { printf '%d passed, %d failed\n' "$PASS" "$FAIL"; [ "$FAIL" -eq 0 ]; }
