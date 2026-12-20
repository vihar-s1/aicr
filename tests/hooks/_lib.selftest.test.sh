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

printf '#!/usr/bin/env bash\nexit 0\n' > "$FIXTURES/quick.sh"
big=$(head -c 200000 /dev/zero | tr '\0' 'x')
run_hook ./quick.sh "$big"
assert_eq "sigpipe guard rc" 0 "$HOOK_RC"

empty="$FIXTURES/emptybin"
mkdir -p "$empty"
skip_err=$(PATH="$empty" /bin/bash -c "source '$REPO_ROOT/tests/hooks/_lib.sh'" 2>&1 >/dev/null)
skip_rc=$?
if command -v jq >/dev/null 2>&1; then
  assert_eq "jq-missing rc" 0 "$skip_rc"
  assert_contains "jq-missing skip msg" "$skip_err" "[SKIP]"
fi

finish
