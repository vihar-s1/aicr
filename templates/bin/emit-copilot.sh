#!/usr/bin/env bash
# emit-copilot.sh — generate .github/copilot-instructions.md from .ai/CLAUDE.md + .ai/tools.md.
#
# GitHub Copilot reads repo instructions from .github/copilot-instructions.md.
# The .ai/ folder stays the single source of truth; this file is fully
# generated, never hand-edited.
#
#   emit-copilot.sh                       # write ./.github/copilot-instructions.md
#   emit-copilot.sh --dir ../some-project # write that project's copy
#   emit-copilot.sh --check               # exit 1 if out of sync, print diff
#
# Exit 0 = written (or already in sync). Exit 1 = --check and out of sync
# or output missing. Exit 2 = missing input file. Exit 64 = unknown argument.

set -uo pipefail

EMIT_NAME=emit-copilot
EMIT_OUT_REL=.github/copilot-instructions.md
EMIT_MKDIR=1

# shellcheck source=emit-common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/emit-common.sh"

emit_main "$@"
