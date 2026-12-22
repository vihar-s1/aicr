#!/usr/bin/env bash
# jq-merge.sh — deep-merge a JSON object into a JSON file, idempotently.
#
#   jq-merge.sh --target f.json < patch.json       # merge stdin into f.json
#   jq-merge.sh --target f.json --source patch.json
#   jq-merge.sh --target f.json --source p.json --check   # exit 1 if it would change
#
# Both top-level values must be JSON objects. Objects merge recursively;
# ARRAYS ARE REPLACED, not concatenated — the source array wins. The target
# is created as {} (parent dirs included) when absent. Output is pretty
# printed by jq with a trailing newline, so repeated runs are byte-stable.
#
# Exit 0 = written (or in sync). Exit 1 = --check and out of sync.
# Exit 2 = missing target dir / source file. Exit 3 = jq not installed.
# Exit 4 = invalid JSON or non-object top level. Exit 64 = unknown argument.

set -uo pipefail

TARGET=""
SOURCE=""
mode="write"

while [ $# -gt 0 ]; do
  case "$1" in
    --target) [ $# -ge 2 ] || { printf '%s needs a value\n' "$1" >&2; exit 64; }
              TARGET="$2"; shift 2 ;;
    --source) [ $# -ge 2 ] || { printf '%s needs a value\n' "$1" >&2; exit 64; }
              SOURCE="$2"; shift 2 ;;
    --check)  mode="check"; shift ;;
    -h|--help)
      sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) printf 'unknown argument: %s\n' "$1" >&2; exit 64 ;;
  esac
done

[ -n "$TARGET" ] || { printf '--target is required\n' >&2; exit 64; }
command -v jq >/dev/null 2>&1 || { printf 'jq is required\n' >&2; exit 3; }

tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT

if [ -n "$SOURCE" ]; then
  [ -r "$SOURCE" ] || { printf 'cannot read source %s\n' "$SOURCE" >&2; exit 2; }
  cp "$SOURCE" "$tmp/src" || exit 2
else
  cat > "$tmp/src" || exit 2
fi

if [ -e "$TARGET" ]; then
  [ -r "$TARGET" ] || { printf 'cannot read target %s\n' "$TARGET" >&2; exit 2; }
  cp "$TARGET" "$tmp/tgt" || exit 2
else
  parent=$(dirname "$TARGET")
  if [ "$mode" = write ]; then
    mkdir -p "$parent" || { printf 'cannot create %s\n' "$parent" >&2; exit 2; }
  fi
  printf '{}\n' > "$tmp/tgt"
fi

for f in tgt src; do
  if ! jq -e 'type == "object"' "$tmp/$f" >/dev/null 2>&1; then
    [ "$f" = tgt ] && what="target $TARGET" || what=source
    printf '%s is not a valid JSON object\n' "$what" >&2
    exit 4
  fi
done

jq -n --slurpfile t "$tmp/tgt" --slurpfile s "$tmp/src" '$t[0] * $s[0]' > "$tmp/merged" || exit 4
jq . "$tmp/merged" > "$tmp/out" || exit 4

if [ -e "$TARGET" ] && cmp -s "$tmp/out" "$TARGET"; then
  exit 0
fi

if [ "$mode" = check ]; then
  printf '%s would change\n' "$TARGET" >&2
  exit 1
fi

cp "$tmp/out" "$TARGET" || { printf 'cannot write %s\n' "$TARGET" >&2; exit 2; }
