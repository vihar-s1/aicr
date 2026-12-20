#!/usr/bin/env bash
# Tests for `validate.sh --check` (emitter drift detection).
cd "$(dirname "$0")/.." || exit 1

TARGET=.cursorrules
SNAP=$(mktemp)
HAD=no
[ -f "$TARGET" ] && { cp -p "$TARGET" "$SNAP"; HAD=yes; }
restore() {
  if [ "$HAD" = yes ]; then cp -p "$SNAP" "$TARGET"; else rm -f "$TARGET"; fi
  rm -f "$SNAP"
}
trap restore EXIT

fail() { echo "FAIL: $1"; exit 1; }

out=$(./validate.sh --check . 2>&1); rc=$?
[ "$rc" -eq 0 ] || fail "1 clean tree exit $rc: $out"
case "$out" in *"0 failed"*) ;; *) fail "1 missing '0 failed': $out" ;; esac

[ "$HAD" = yes ] || fail "no $TARGET to probe"
printf '# drift-probe\n' >> "$TARGET"
out=$(./validate.sh --check . 2>&1); rc=$?
[ "$rc" -eq 1 ] || fail "2 drift exit $rc: $out"
case "$out" in *drift*) ;; *) fail "2 missing 'drift': $out" ;; esac

restore
trap - EXIT
HAD=no; SNAP=/dev/null
out=$(./validate.sh --check . 2>&1); rc=$?
[ "$rc" -eq 0 ] || fail "3 not restored, exit $rc"

echo "validate --check: all assertions passed"
