#!/usr/bin/env bash
source "$(dirname "$0")/_lib.sh"
unset AICR_DIR
HOOK="$REPO_ROOT/templates/hooks/exclude-guard.sh"
case "$HOOK_CWD" in
  "$FIXTURES"/*) ;;
  *) echo "FAIL: HOOK_CWD outside FIXTURES: $HOOK_CWD" >&2; exit 1 ;;
esac
mkdir -p "$HOOK_CWD/.ai"
cat > "$HOOK_CWD/.ai/exclusions.md" <<'EOT'
# comment
**/.env
**/.env.*
!**/.env.example
!**/.env.sample
secrets/
**/*.pem
**/*.ipynb
EOT

payload() { jq -nc --arg p "$1" "{tool_name:\"Read\",tool_input:{$2:\$p}}"; }

run_hook "$HOOK" "$(payload "$HOOK_CWD/.env" file_path)"
assert_eq "env blocked rc" 2 "$HOOK_RC"
assert_contains "env blocked msg" "$HOOK_ERR" "Blocked by"

run_hook "$HOOK" "$(payload "$HOOK_CWD/secrets/a.txt" file_path)"
assert_eq "secrets dir blocked rc" 2 "$HOOK_RC"

run_hook "$HOOK" "$(payload "config/key.pem" file_path)"
assert_eq "relative pem blocked rc" 2 "$HOOK_RC"

run_hook "$HOOK" "$(payload "$HOOK_CWD/src/main.go" file_path)"
assert_eq "allowed file rc" 0 "$HOOK_RC"
assert_eq "allowed file stderr" "" "$HOOK_ERR"

run_hook "$HOOK" "$(payload "/tmp/outside/.env" file_path)"
assert_eq "absolute outside project rc" 0 "$HOOK_RC"

run_hook "$HOOK" "$(payload "../x/.env" file_path)"
assert_eq "parent-relative rc" 0 "$HOOK_RC"

run_hook "$HOOK" '{"tool_name":"Read","tool_input":{}}'
assert_eq "no path rc" 0 "$HOOK_RC"

run_hook "$HOOK" "$(payload "secrets/leaked.key" path)"
assert_eq "tool_input.path dir-rule blocked rc" 2 "$HOOK_RC"

run_hook "$HOOK" "$(payload "nb/analysis.ipynb" notebook_path)"
assert_eq "notebook_path blocked rc" 2 "$HOOK_RC"
assert_contains "notebook_path blocked stderr" "$HOOK_ERR" "Blocked by"

run_hook "$HOOK" '{not json'
assert_eq "malformed json fail-open rc" 0 "$HOOK_RC"

run_hook "$HOOK" "$(payload "$HOOK_CWD/.env.production" file_path)"
assert_eq "env.production blocked rc" 2 "$HOOK_RC"
run_hook "$HOOK" "$(payload "app/.env.staging" file_path)"
assert_eq "env.staging blocked rc" 2 "$HOOK_RC"
run_hook "$HOOK" "$(payload "$HOOK_CWD/.env.example" file_path)"
assert_eq "env.example negated rc" 0 "$HOOK_RC"
assert_eq "env.example negated stderr" "" "$HOOK_ERR"
run_hook "$HOOK" "$(payload "app/.env.sample" file_path)"
assert_eq "env.sample negated rc" 0 "$HOOK_RC"

printf '%s\n' '**/.env.*' '!**/.env.example' '**/.env.example' > "$HOOK_CWD/.ai/exclusions.md"
run_hook "$HOOK" "$(payload ".env.example" file_path)"
assert_eq "re-block after negation rc" 2 "$HOOK_RC"

printf '%s\n' '!**/.env.example' > "$HOOK_CWD/.ai/exclusions.md"
run_hook "$HOOK" "$(payload ".env.example" file_path)"
assert_eq "negation without prior block rc" 0 "$HOOK_RC"

rm -f "$HOOK_CWD/.ai/exclusions.md"
run_hook "$HOOK" "$(payload "$HOOK_CWD/.env" file_path)"
assert_eq "missing exclusions file rc" 0 "$HOOK_RC"

mkdir -p "$FIXTURES/real-root/project/.ai"
printf '%s\n' '**/.env*' > "$FIXTURES/real-root/project/.ai/exclusions.md"
ln -s "$FIXTURES/real-root/project" "$FIXTURES/sym-root"
saved_cwd=$HOOK_CWD
HOOK_CWD="$FIXTURES/sym-root"
run_hook "$HOOK" "$(payload "$HOOK_CWD/.env" file_path)"
assert_eq "symlinked cwd blocked rc" 2 "$HOOK_RC"
assert_contains "symlinked cwd blocked msg" "$HOOK_ERR" "Blocked by"
HOOK_CWD=$saved_cwd

finish
