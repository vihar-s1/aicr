#!/usr/bin/env bash
# append-toml.sh — idempotently ensure a TOML section and/or key exists.
#
#   append-toml.sh --target c.toml --section mcp --key model --value '"opus"'
#   append-toml.sh --target c.toml --section mcp          # header only
#   append-toml.sh --target c.toml --key top --value 1    # key at file top level
#   append-toml.sh --target c.toml ... --check            # exit 1 if a change is pending
#
# Never edits or removes existing lines. Section match is the exact line
# `[name]`; `[name.sub]` is a different section. A key counts as present when
# a line in the section starts with `key =`; `model` does not match
# `model_fast`. --value is written verbatim, so the caller quotes strings.
# The target is created empty if absent. Output keeps one trailing newline.
#
# Exit 0 = written (or already present). Exit 1 = --check and change pending.
# Exit 2 = target dir not writable. Exit 4 = nothing to do (no section, no key).
# Exit 64 = unknown argument, or --key without --value.

set -uo pipefail

TARGET=""
SECTION=""
KEY=""
VALUE=""
have_value=0
mode="write"

while [ $# -gt 0 ]; do
  case "$1" in
    --target|--section|--key|--value)
      [ $# -ge 2 ] || { printf '%s needs a value\n' "$1" >&2; exit 64; }
      case "$1" in
        --target)  TARGET="$2" ;;
        --section) SECTION="$2" ;;
        --key)     KEY="$2" ;;
        --value)   VALUE="$2"; have_value=1 ;;
      esac
      shift 2 ;;
    --check) mode="check"; shift ;;
    -h|--help)
      sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) printf 'unknown argument: %s\n' "$1" >&2; exit 64 ;;
  esac
done

[ -n "$TARGET" ] || { printf '--target is required\n' >&2; exit 64; }
if [ -n "$KEY" ] && [ "$have_value" -eq 0 ]; then
  printf '--key requires --value\n' >&2; exit 64
fi
if [ -z "$SECTION" ] && [ -z "$KEY" ]; then
  printf 'nothing to do: give --section and/or --key\n' >&2; exit 4
fi

tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT

if [ -e "$TARGET" ]; then
  [ -r "$TARGET" ] || { printf 'cannot read %s\n' "$TARGET" >&2; exit 2; }
  cp "$TARGET" "$tmp/in" || exit 2
else
  : > "$tmp/in"
fi

# awk exits 3 when nothing needs adding; otherwise it prints the new file.
# Header and key comparisons are plain string tests, so no regex escaping.
# Values pass via ENVIRON, not -v, because -v interprets backslash escapes.
SECTION="$SECTION" KEY="$KEY" VALUE="$VALUE" awk '
  BEGIN { section = ENVIRON["SECTION"]; key = ENVIRON["KEY"]; value = ENVIRON["VALUE"] }
  function rtrim(s) { sub(/[ \t\r]+$/, "", s); return s }
  function has_key(l,   rest) {
    if (substr(l, 1, length(key)) != key) return 0
    rest = substr(l, length(key) + 1)
    return rest ~ /^[ \t]*=/
  }
  { L[++n] = $0 }
  END {
    start = 1; stop = n; found = (section == "")
    if (section != "") {
      for (i = 1; i <= n; i++) if (rtrim(L[i]) == "[" section "]") { found = 1; start = i + 1; break }
      if (found) for (i = start; i <= n; i++) if (L[i] ~ /^\[/) { stop = i - 1; break }
    } else {
      for (i = 1; i <= n; i++) if (L[i] ~ /^\[/) { stop = i - 1; break }
    }
    if (found && key != "") {
      for (i = start; i <= stop; i++) if (has_key(L[i])) exit 3
    } else if (found) exit 3
    if (!found) {
      for (i = 1; i <= n; i++) print L[i]
      if (n > 0) print ""
      print "[" section "]"
      if (key != "") print key " = " value
      exit 0
    }
    ins = start - 1
    for (i = stop; i >= start; i--) if (L[i] !~ /^[ \t\r]*$/) { ins = i; break }
    if (ins == 0) print key " = " value
    for (i = 1; i <= n; i++) {
      print L[i]
      if (i == ins) print key " = " value
    }
  }
' "$tmp/in" > "$tmp/out"
rc=$?
[ "$rc" -eq 3 ] && exit 0
[ "$rc" -eq 0 ] || { printf 'awk failed\n' >&2; exit 2; }

if [ "$mode" = check ]; then
  printf '%s would change\n' "$TARGET" >&2
  exit 1
fi

mkdir -p "$(dirname "$TARGET")" || { printf 'cannot create dir for %s\n' "$TARGET" >&2; exit 2; }
cp "$tmp/out" "$TARGET" || { printf 'cannot write %s\n' "$TARGET" >&2; exit 2; }
