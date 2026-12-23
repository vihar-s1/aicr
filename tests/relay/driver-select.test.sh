#!/usr/bin/env bash
# Text assertions for the relay <driver> key and orchestrator Driver selection section.
set -u
cd "$(dirname "$0")/../.." || exit 1
. tests/bin/_lib.sh

T=templates/relay/project.md.template
O=templates/relay/agents/orchestrator.md
sec=$(awk '/^## Driver selection/{f=1;next} /^## /{f=0} f' "$O")

assert_eq "a: <driver> backtick key/value" 1 "$(grep -cE '^(- )?`<driver>` = `(llm|script)`' "$T")"
assert_eq "b: Driver selection heading" 1 "$(grep -c '^## Driver selection$' "$O")"
for w in relay.sh llm script; do
  assert_eq "c: section mentions $w" 1 "$(printf '%s\n' "$sec" | grep -qF "$w" && echo 1 || echo 0)"
done
assert_eq "d: unknown driver -> fatal_context" 1 "$(printf '%s\n' "$sec" | grep -Eq 'unknown_driver.*' && printf '%s\n' "$sec" | grep -q fatal_context && echo 1 || echo 0)"
finish
