#!/usr/bin/env bash
# Tests for templates/bin/append-toml.sh (idempotent TOML section/key helper).
cd "$(dirname "$0")/../.." || exit 1
. tests/bin/_lib.sh
AT=templates/bin/append-toml.sh

nl='
'
f="$FIXTURES/c.toml"
fresh() { printf '%s' "$1" > "$f"; }
body() { cat "$f"; }

: > "$f"
run bash "$AT" --target "$f" --section mcp --key model --value 1
assert_eq "1 empty file (rc)" 0 "$RC"
assert_eq "1 empty file (body)" "[mcp]${nl}model = 1" "$(body)"

fresh "[mcp]${nl}a = 1${nl}${nl}[other]${nl}b = 2${nl}"
run bash "$AT" --target "$f" --section mcp --key model --value 3
assert_eq "2 key in existing section" "[mcp]${nl}a = 1${nl}model = 3${nl}${nl}[other]${nl}b = 2" "$(body)"

before=$(body)
run bash "$AT" --target "$f" --section mcp --key model --value 3
assert_eq "3 no-op (rc)" 0 "$RC"
assert_eq "3 no-op (body)" "$before" "$(body)"

fresh "x = 1${nl}"
run bash "$AT" --target "$f" --section tools
assert_eq "4 section alone" "x = 1${nl}${nl}[tools]" "$(body)"
before=$(body)
run bash "$AT" --target "$f" --section tools
assert_eq "4 section alone again" "$before" "$(body)"

fresh "[a]${nl}"
run bash "$AT" --target "$f" --section a --key k --value 1 --check
assert_eq "5 check pending" 1 "$RC"
assert_eq "5 check no write" "[a]" "$(body)"
run bash "$AT" --target "$f" --section a --key k --value 1
run bash "$AT" --target "$f" --section a --key k --value 1 --check
assert_eq "5 check in sync" 0 "$RC"

fresh "[a.b]${nl}k = 1${nl}"
run bash "$AT" --target "$f" --section a --key k --value 2
assert_eq "6 subsection distinct" "[a.b]${nl}k = 1${nl}${nl}[a]${nl}k = 2" "$(body)"

fresh "[m]${nl}model_fast = 1${nl}"
run bash "$AT" --target "$f" --section m --key model --value 2
assert_eq "7 prefix collision" "[m]${nl}model_fast = 1${nl}model = 2" "$(body)"
fresh "[m]${nl}model   = 1${nl}"
run bash "$AT" --target "$f" --section m --key model --value 2
assert_eq "7 spaced key present" "[m]${nl}model   = 1" "$(body)"

run bash "$AT" --target "$f" --section m --key model
assert_eq "8 key without value" 64 "$RC"

run bash "$AT" --target "$f"
assert_eq "9 nothing to do" 4 "$RC"

: > "$f"
run bash "$AT" --target "$f" --section s --key k --value '"opus"'
assert_eq "10 value verbatim" "[s]${nl}k = \"opus\"" "$(body)"

: > "$f"
run bash "$AT" --target "$f" --section s --key p --value '"C:\\path\n"'
assert_eq "11 backslash verbatim" "[s]${nl}p = \"C:\\\\path\\n\"" "$(body)"
assert_eq "11 no extra lines" 2 "$(wc -l < "$f" | tr -d ' ')"

run bash "$AT" --target "$f" --bogus
assert_eq "extra unknown flag" 64 "$RC"

finish
