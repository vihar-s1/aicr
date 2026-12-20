#!/usr/bin/env bash
# emit-cursor.sh — generate .cursorrules from .ai/CLAUDE.md + .ai/tools.md.
#
# Cursor reads project rules from .cursorrules. The .ai/ folder stays the
# single source of truth; this file is fully generated, never hand-edited.
#
#   emit-cursor.sh                       # write ./.cursorrules
#   emit-cursor.sh --dir ../some-project # write that project's .cursorrules
#   emit-cursor.sh --check               # exit 1 if out of sync, print diff
#
# Exit 0 = written (or already in sync). Exit 1 = --check and out of sync
# or output missing. Exit 2 = missing input file. Exit 64 = unknown argument.


set -uo pipefail

EMIT_NAME=emit-cursor
EMIT_OUT_REL=.cursorrules
EMIT_MKDIR=0

# shellcheck source=emit-common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/emit-common.sh"

emit_main "$@"
