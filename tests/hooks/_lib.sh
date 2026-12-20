# Sourced test helper for hook tests. Do not execute directly.
if ! command -v jq >/dev/null 2>&1; then
  printf '%s\n' '[SKIP] jq not installed — hook tests require jq' >&2
  exit 0
fi
PASS=0
FAIL=0
REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
FIXTURES=$(mktemp -d)
FIXTURES=$(cd "$FIXTURES" && pwd -P)
trap 'rm -rf "$FIXTURES"' EXIT
mkdir -p "$FIXTURES/project"
HOOK_CWD="${HOOK_CWD:-$FIXTURES/project}"
mkdir -p "$HOOK_CWD"
HOOK_CWD=$(cd "$HOOK_CWD" && pwd -P)

run_hook() {
  local hook
  hook=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
  printf '%s' "$2" > "$FIXTURES/in"
  ( cd "$HOOK_CWD" && set -uo pipefail && bash "$hook" <"$FIXTURES/in" >"$FIXTURES/out" 2>"$FIXTURES/err" )
  HOOK_RC=$?
  HOOK_OUT=$(cat "$FIXTURES/out")
  HOOK_ERR=$(cat "$FIXTURES/err")
}

assert_eq() {
  if [ "$2" = "$3" ]; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
    echo "FAIL: $1 expected=[$2] actual=[$3]"
  fi
  return 0
}

assert_contains() {
  case "$2" in
    *"$3"*) PASS=$((PASS + 1)) ;;
    *)
      FAIL=$((FAIL + 1))
      echo "FAIL: $1 missing=[$3]"
      ;;
  esac
  return 0
}

finish() {
  echo "$PASS passed, $FAIL failed"
  [ "$FAIL" -eq 0 ] && exit 0
  exit 1
}
