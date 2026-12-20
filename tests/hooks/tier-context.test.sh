#!/usr/bin/env bash
source "$(dirname "$0")/_lib.sh"
printf '[bash target] %s (%s)\n' "$BASH" "$BASH_VERSION" >&2
unset AICR_DIR
HOOK="$REPO_ROOT/templates/hooks/tier-context.sh"
STDIN='{"hook_event_name":"SessionStart"}'
mkdir -p "$HOOK_CWD/.ai"

ctx() { printf '%s' "$HOOK_OUT" | jq -r '.hookSpecificOutput.additionalContext'; }

write_full_config() {  # <path>
  cat > "$1" <<'CFG'
MODEL_FAST=m-fast
MODEL_BALANCED=m-bal
MODEL_DEEP=m-deep
EFFORT_FAST=low
EFFORT_BALANCED=medium
EFFORT_DEEP=high
EFFORT_DEFAULT=medium
ROUTE_FAST="search,grep,find"
ROUTE_BALANCED="plan,summarize"
ROUTE_DEEP="review,audit"
CFG
}

# 1. Valid JSON and envelope
write_full_config "$HOOK_CWD/.ai/config"
run_hook "$HOOK" "$STDIN"
assert_eq "full rc" 0 "$HOOK_RC"
assert_eq "full stderr" "" "$HOOK_ERR"
assert_eq "envelope hookEventName" "SessionStart" "$(jq -r .hookSpecificOutput.hookEventName <<<"$HOOK_OUT")"
printf '%s' "$HOOK_OUT" | jq -e . >/dev/null
assert_eq "valid json" 0 $?

# 2. Route markers, model and effort fields
body=$(ctx)
assert_contains "route FAST" "$body" "← search,grep,find"
assert_contains "route BALANCED" "$body" "← plan,summarize"
assert_contains "route DEEP" "$body" "← review,audit"
assert_contains "model fast" "$body" "model=m-fast"
assert_contains "model balanced" "$body" "model=m-bal"
assert_contains "model deep" "$body" "model=m-deep"
assert_contains "effort deep" "$body" "effort=high"
assert_contains "default effort" "$body" "Default effort is medium."

# 3. JSON escape round-trip
: > "$HOOK_CWD/.ai/config"
cat > "$HOOK_CWD/.ai/config" <<'CFG'
MODEL_FAST=m-fast
ROUTE_FAST='say "hi" a\\b'
CFG
run_hook "$HOOK" "$STDIN"
body=$(ctx)
assert_contains "escaped route" "$body" '← say "hi" a\\b'
jq -e . <<<"$HOOK_OUT" >/dev/null
assert_eq "parses with escapes" 0 $?

# 3b. Single backslash
printf '%s\n' 'MODEL_FAST=m-fast' "ROUTE_FAST='a\\b'" > "$HOOK_CWD/.ai/config"
run_hook "$HOOK" "$STDIN"
body=$(ctx)
assert_contains "single backslash" "$body" '← a\b'
jq -e . <<<"$HOOK_OUT" >/dev/null
assert_eq "single backslash parses" 0 $?

# 3c. Tab character
printf 'MODEL_FAST=m-fast\nROUTE_FAST='"'"'a\tb'"'"'\n' > "$HOOK_CWD/.ai/config"
run_hook "$HOOK" "$STDIN"
body=$(ctx)
assert_contains "tab preserved" "$body" "← a"$'\t'"b"
jq -e . <<<"$HOOK_OUT" >/dev/null
assert_eq "tab parses" 0 $?

# 3d. Multi-line value
printf 'MODEL_FAST=m-fast\nROUTE_FAST='"'"'line1\nline2'"'"'\n' > "$HOOK_CWD/.ai/config"
run_hook "$HOOK" "$STDIN"
jq -e . <<<"$HOOK_OUT" >/dev/null
assert_eq "multiline parses" 0 $?
assert_eq "multiline two lines" 2 "$(jq -r .hookSpecificOutput.additionalContext <<<"$HOOK_OUT" | grep -c 'line[12]$')"

# 4. Partial tiers
: > "$HOOK_CWD/.ai/config"
printf 'MODEL_DEEP=m-deep\nROUTE_DEEP=review\n' > "$HOOK_CWD/.ai/config"
run_hook "$HOOK" "$STDIN"
body=$(ctx)
assert_contains "has DEEP" "$body" "model=m-deep"
assert_contains "has route" "$body" "← review"
assert_eq "exactly one model row" 1 "$(printf '%s\n' "$body" | grep -c 'model=')"
assert_contains "effort unset" "$body" "effort=unset"
assert_contains "default medium" "$body" "Default effort is medium."

# 5. Missing config
rm -f "$HOOK_CWD/.ai/config"
run_hook "$HOOK" "$STDIN"
assert_eq "missing rc" 0 "$HOOK_RC"
assert_eq "missing stderr" "" "$HOOK_ERR"
assert_eq "empty degrade" '{}' "$HOOK_OUT"

# 6. No models configured
: > "$HOOK_CWD/.ai/config"
printf 'EFFORT_DEFAULT=low\nROUTE_FAST=x\n' > "$HOOK_CWD/.ai/config"
run_hook "$HOOK" "$STDIN"
assert_eq "no models rc" 0 "$HOOK_RC"
assert_eq "no models out" '{}' "$HOOK_OUT"

# 7. Unsourceable config
: > "$HOOK_CWD/.ai/config"
printf 'MODEL_FAST=(\n' > "$HOOK_CWD/.ai/config"
run_hook "$HOOK" "$STDIN"
assert_eq "syntax error rc" 0 "$HOOK_RC"
assert_eq "syntax error stderr" "" "$HOOK_ERR"
assert_eq "syntax error out" '{}' "$HOOK_OUT"

# 8. AICR_DIR override
rm -f "$HOOK_CWD/.ai/config"
mkdir -p "$HOOK_CWD/alt"
write_full_config "$HOOK_CWD/alt/config"
export AICR_DIR="$HOOK_CWD/alt"
run_hook "$HOOK" "$STDIN"
body=$(ctx)
assert_contains "alt dir used" "$body" "model=m-fast"
unset AICR_DIR

# 9. Empty stdin ignored
write_full_config "$HOOK_CWD/.ai/config"
run_hook "$HOOK" ''
assert_eq "empty stdin rc" 0 "$HOOK_RC"
assert_eq "empty stdin stderr" "" "$HOOK_ERR"
printf '%s' "$HOOK_OUT" | jq -e . >/dev/null
assert_eq "empty stdin valid json" 0 $?

finish
