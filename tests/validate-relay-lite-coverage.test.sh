#!/usr/bin/env bash
# Asserts validate.sh warns when a RELAY_LITE_* role is bound to an empty MODEL_<TIER>.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }

cp -R "$ROOT/.ai" "$TMP/.ai"
cp "$ROOT/.gitignore" "$TMP/.gitignore"
CFG="$TMP/.ai/config"

set_kv() {
  local key="$1" val="$2" tmp="$TMP/config.new"
  if grep -qE "^$key=" "$CFG"; then
    sed -E "s|^$key=.*|$key=$val|" "$CFG" > "$tmp"
  else
    { cat "$CFG"; echo "$key=$val"; } > "$tmp"
  fi
  mv "$tmp" "$CFG"
}

run_validate() {
  OUT="$("$ROOT/validate.sh" "$TMP" 2>&1)"
  RC=$?
}

set_kv RELAY_LITE_CODER FAST
set_kv MODEL_FAST ""
run_validate
[ "$RC" -eq 0 ] || fail "empty MODEL_FAST: expected exit 0, got $RC"
grep -q 'RELAY_LITE_\* bound to empty model' <<< "$OUT" || fail "LITE warning missing"
grep -q 'unset:.*MODEL_FAST' <<< "$OUT" || fail "unset:MODEL_FAST missing"

set_kv MODEL_FAST haiku
run_validate
[ "$RC" -eq 0 ] || fail "populated MODEL_FAST: expected exit 0, got $RC"
if grep -q 'RELAY_LITE_\* bound to empty model' <<< "$OUT"; then
  fail "LITE warning present with populated MODEL_FAST"
fi

grep -q 'local tier_key' "$ROOT/validate.sh" || fail "tier_key not declared local in validate.sh"

echo "tests/validate-relay-lite-coverage: all assertions passed"
