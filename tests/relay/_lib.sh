# Relay driver test helpers: sources the generic helpers and adds jq-based ones.
_here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../bin/_lib.sh
. "$_here/../bin/_lib.sh"
AICR_ROOT="$(cd "$_here/../.." && pwd)"
RELAY_SH="$AICR_ROOT/templates/relay/bin/relay.sh"
RELAY_FIXTURES="$AICR_ROOT/templates/relay/fixtures"

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP jq not installed"
  exit 0
fi

# make_tmp_project_md <dir>: write <dir>/project.md with minimal placeholders.
make_tmp_project_md() {
  local d="$1"
  mkdir -p "$d/.ai/relay"
  cat >"$d/project.md" <<MD
# test project

- \`<project_root>\` = \`$d\`
- \`<tracker_path>\` = \`$d/.ai/relay/tracker.md\`
- \`<changes_log_path>\` = \`$d/.ai/relay/CHANGES.md\`
- \`<run_log_path>\` = \`$d/.ai/relay/run.log\`
- \`<cmd_typecheck>\` = \`true\`
- \`<cmd_test>\` = \`true\`
- \`<cmd_test_unit>\` = \`true\`
- \`<fix_pass_limit>\` = \`2\`

\`<cleanup_mode>\` = \`dry-run\`
MD
}

# assert_jq_eq <json_string> <jq_expr> <expected>
assert_jq_eq() {
  local actual
  actual="$(printf '%s' "$1" | jq -r "$2" 2>&1)"
  assert_eq "jq $2" "$3" "$actual"
}

# assert_log_contains <file> <regex>
assert_log_contains() {
  if grep -Eq -- "$2" "$1"; then PASS=$((PASS + 1)); printf 'ok   log has /%s/\n' "$2"
  else FAIL=$((FAIL + 1)); printf 'FAIL log missing /%s/\n' "$2"; fi
}

assert_log_lacks() {
  if grep -Eq -- "$2" "$1"; then FAIL=$((FAIL + 1)); printf 'FAIL log has /%s/\n' "$2"
  else PASS=$((PASS + 1)); printf 'ok   log lacks /%s/\n' "$2"; fi
}

# drive_relay <scenario-dir> [extra args]: sets OUT, RC, PROJ (tmp project dir), LOG.
drive_relay() {
  local scen="$1"; shift
  PROJ="$(mktemp -d "$FIXTURES/proj.XXXXXX")"
  make_tmp_project_md "$PROJ"
  LOG="$PROJ/.ai/relay/run.log"
  run env RELAY_MOCK_DIR="$scen" bash "$RELAY_SH" --project "$PROJ/project.md" "$@"
}
