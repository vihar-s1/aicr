#!/usr/bin/env bash
source "$(dirname "$0")/_lib.sh"
unset AICR_DIR
command -v jq >/dev/null 2>&1 || { finish; exit 0; }
HOOK="$REPO_ROOT/templates/hooks/exclude-guard.sh"
mkdir -p "$HOOK_CWD/.ai"
cat > "$HOOK_CWD/.ai/exclusions.md" <<'EOT'
# comment
**/.env*
secrets/
**/*.pem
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

run_hook "$HOOK" "$(payload "config/key.pem" path)"
assert_eq "tool_input.path blocked rc" 2 "$HOOK_RC"

run_hook "$HOOK" '{not json'
assert_eq "malformed json fail-open rc" 0 "$HOOK_RC"

rm -f "$HOOK_CWD/.ai/exclusions.md"
run_hook "$HOOK" "$(payload "$HOOK_CWD/.env" file_path)"
assert_eq "missing exclusions file rc" 0 "$HOOK_RC"

finish
