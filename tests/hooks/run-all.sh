#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
X=0
Y=0
shopt -s nullglob
for f in *.test.sh; do
  if bash "$f"; then
    X=$((X + 1))
  else
    Y=$((Y + 1))
    echo "FAILED: $f"
  fi
done
Z=$((X + Y))
if [ "$Z" -eq 0 ]; then
  printf '%s\n' 'tests/hooks: no *.test.sh files found' >&2
  exit 2
fi
echo "hooks: $X files passed, $Y failed"
[ "$Y" -eq 0 ]
