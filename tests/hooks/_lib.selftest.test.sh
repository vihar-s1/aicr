#!/usr/bin/env bash
source "$(dirname "$0")/_lib.sh"

cat > "$FIXTURES/stub.sh" <<'STUB'
#!/usr/bin/env bash
in=$(cat)
echo "got:$in"
echo "err" >&2
exit 3
STUB
chmod +x "$FIXTURES/stub.sh"

assert_eq "eq" "1" "1"
assert_contains "contains" "hello world" "world"

cd "$FIXTURES" || exit 1
run_hook ./stub.sh '{"a":"x\\ny"}'
assert_eq "rc" 3 "$HOOK_RC"
assert_contains "out" "$HOOK_OUT" '{"a":"x\\ny"}'
assert_contains "err" "$HOOK_ERR" "err"

finish
