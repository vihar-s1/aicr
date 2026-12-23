#!/usr/bin/env bash
# setup.sh — aicr setup
#
#   ./setup.sh --init [DIR]   scaffold .ai/ into a project and wire the hooks
#   ./setup.sh --self [DIR]   same as --init, then overlay self/* on top of .ai/
#                             (used to regenerate aicr's own dog-food; DIR
#                             defaults to the aicr repo itself)
#   ./setup.sh --relay [DIR]  install relay orchestrator + role skills into ~/.claude/
#   ./setup.sh --tools        install token-optimization tooling for Claude Code
#   ./setup.sh --target <claude|codex|qwen|dsh>  which assistant to target (default: claude)
#   ./setup.sh --help         this message
#
# All modes are idempotent. --tools backs up ~/.claude/settings.json before
# every mutation and verifies the file is still valid JSON afterwards.

set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETTINGS="$HOME/.claude/settings.json"

MODE=""
TARGET_AI="claude"
TARGET="."
SKIP_HEADROOM=false
SKIP_RTK=false
COMPRESSION=""
COMPRESSION_EXPLICIT=false
ASSUME_YES=false

PASS=0; FAIL=0; SKIP=0

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

step() { echo -e "\n${BOLD}${CYAN}▶ $1${RESET}"; }
ok()   { echo -e "  ${GREEN}✓${RESET} $1"; PASS=$((PASS+1)); }
skip() { echo -e "  ${YELLOW}↩${RESET} $1"; SKIP=$((SKIP+1)); }
fail() { echo -e "  ${RED}✗${RESET} $1"; FAIL=$((FAIL+1)); }
info() { echo -e "  ${YELLOW}→${RESET} $1"; }

usage() {
  sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  cat <<'EOF'

Options:
  --target {claude|codex|qwen|dsh}  which assistant to target (default: claude)

Options for --tools:
  --compression {rtk|headroom|both|none}
                  compression layer; both can double-trim (default: both)
  --no-headroom   deprecated; use --compression rtk
  --yes           don't prompt before running third-party install scripts

What --tools installs, and how each one activates:

  RTK          CLI output compression      automatic, PreToolUse hook on Bash
  Caveman      output verbosity reduction  /caveman in a session
  cbm          AST knowledge graph         ask the assistant to index a repo
  Headroom     context compression proxy   immediately (headroom unwrap claude)
  context-mode tool output sandboxing      manual /plugin commands, printed at the end

See docs/token-optimization.md for what each one does and what it claims to save.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --init)        MODE=init; [ $# -gt 1 ] && [[ "$2" != --* ]] && { TARGET="$2"; shift; } ;;
    --self)        MODE=self; TARGET="$REPO"; [ $# -gt 1 ] && [[ "$2" != --* ]] && { TARGET="$2"; shift; } ;;
    --relay)       MODE=relay; [ $# -gt 1 ] && [[ "$2" != --* ]] && { TARGET="$2"; shift; } ;;
    --tools)       MODE=tools ;;
    --no-headroom) SKIP_HEADROOM=true; COMPRESSION_EXPLICIT=true ;;
    --compression)
      [ $# -ge 2 ] && [[ "$2" != --* ]] || { printf '%s\n' '--compression requires a value' >&2; exit 1; }
      COMPRESSION="$2"; COMPRESSION_EXPLICIT=true; shift 2; continue ;;
    --target)
      [ $# -ge 2 ] || { echo '--target requires a value' >&2; exit 1; }
      TARGET_AI="$2"; shift 2; continue ;;
    --yes|-y)      ASSUME_YES=true ;;
    --help|-h)     usage; exit 0 ;;
    *)             echo "Unknown argument: $1" >&2; usage; exit 1 ;;
  esac
  shift
done

case "$TARGET_AI" in
  claude|codex|qwen|dsh) : ;;
  *)
    echo "[aicr] unknown --target: '$TARGET_AI' (expected claude|codex|qwen|dsh)" >&2
    exit 1 ;;
esac

[ -z "$MODE" ] && { usage; exit 0; }
echo "[aicr] target=$TARGET_AI"

if [ -z "$COMPRESSION" ]; then
  if $SKIP_HEADROOM; then
    COMPRESSION=rtk
    echo "[aicr] --no-headroom is deprecated; use --compression rtk" >&2
  else
    COMPRESSION=both
  fi
fi
case "$COMPRESSION" in
  rtk)      SKIP_HEADROOM=true;  SKIP_RTK=false ;;
  headroom) SKIP_HEADROOM=false; SKIP_RTK=true ;;
  both)     SKIP_HEADROOM=false; SKIP_RTK=false ;;
  none)     SKIP_HEADROOM=true;  SKIP_RTK=true ;;
  *)        echo "Invalid --compression value: '$COMPRESSION' (expected rtk|headroom|both|none)" >&2; exit 1 ;;
esac

if [ "$MODE" = relay ] && [ "$COMPRESSION_EXPLICIT" = true ]; then
  echo "[aicr] --compression / --no-headroom has no effect in --relay mode (compression wiring only applies to --init/--self); ignoring" >&2
fi

confirm() {
  $ASSUME_YES && return 0
  read -rp "  ? $1 [y/N] " reply </dev/tty || return 1
  [[ "$reply" =~ ^[Yy]$ ]]
}

# ── Mode: --init ──────────────────────────────────────────────────────────────

if [ "$MODE" = init ] || [ "$MODE" = self ]; then
  if [ "$MODE" = self ]; then
    echo -e "${BOLD}aicr — composing .ai/ from templates/ + self/ into ${TARGET}${RESET}"
  else
    echo -e "${BOLD}aicr — scaffolding .ai/ into ${TARGET}${RESET}"
  fi
  echo "────────────────────────────────────────────────────────"

  [ -d "$TARGET" ] || { fail "$TARGET is not a directory"; exit 1; }

  step "Templates"
  # --self regenerates every time; --init refuses to overwrite.
  if [ -d "$TARGET/.ai" ] && [ "$MODE" = init ]; then
    skip ".ai/ already exists — not overwriting. Diff against $REPO/templates/ by hand."
  else
    if [ "$MODE" = self ] && [ -d "$TARGET/.ai" ]; then
      rm -rf "$TARGET/.ai"
    fi
    mkdir -p "$TARGET/.ai"
    cp "$REPO"/templates/*.md "$TARGET/.ai/"
    cp "$REPO"/templates/config "$TARGET/.ai/"
    cp -r "$REPO"/templates/hooks "$TARGET/.ai/"
    [ -d "$REPO/templates/bin" ] && cp -r "$REPO"/templates/bin "$TARGET/.ai/"
    chmod +x "$TARGET"/.ai/hooks/*.sh
    [ -d "$TARGET/.ai/bin" ] && chmod +x "$TARGET"/.ai/bin/*.sh 2>/dev/null
    ok ".ai/ created from templates"
  fi

  if [ "$MODE" = self ]; then
    step "Overlay (self/)"
    if [ ! -d "$REPO/self" ]; then
      info "no $REPO/self/ — using templates/ only. Create self/<file> to override"
      info "any template file with project-specific values (model tiers, scope, etc.)."
    else
      overlaid=0
      for src in "$REPO"/self/*; do
        [ -f "$src" ] || continue
        name="$(basename "$src")"
        cp "$src" "$TARGET/.ai/$name"
        overlaid=$((overlaid+1))
      done
      ok "$overlaid file(s) overlaid from self/"
    fi
  fi

  # Per-target memory filenames: see docs/targets.md
  case "$TARGET_AI" in
    codex) LINK_NAME=AGENTS.md ;;
    qwen)  LINK_NAME=QWEN.md ;;
    dsh)   LINK_NAME=AGENTS.md ;;
    *)     LINK_NAME=CLAUDE.md ;;
  esac
  step "$LINK_NAME symlink"
  LINK_PATH="$TARGET/$LINK_NAME"
  cur=$(readlink "$LINK_PATH" 2>/dev/null || true)
  if [ ! -e "$LINK_PATH" ] && [ ! -L "$LINK_PATH" ]; then
    ( cd "$TARGET" && ln -s .ai/CLAUDE.md "$LINK_NAME" )
    ok "$LINK_NAME -> .ai/CLAUDE.md"
  elif [ ! -L "$LINK_PATH" ]; then
    skip "$LINK_NAME exists as a regular file; leaving it"
  elif [ -e "$LINK_PATH" ]; then
    skip "$LINK_NAME is a symlink to $cur; leaving it"
  elif [ "$cur" = ".ai/CLAUDE.md" ] && [ ! -e "$TARGET/.ai/CLAUDE.md" ]; then
    info "WARN: .ai/CLAUDE.md missing; cannot repair $LINK_NAME; skipping"
  else
    backup="$LINK_NAME.bak.$(date +%Y%m%d%H%M%S)"
    if [ -e "$TARGET/$backup" ] || [ -L "$TARGET/$backup" ]; then
      backup="$backup.$$"
    fi
    ( cd "$TARGET" && mv -n "$LINK_NAME" "$backup" && ln -s .ai/CLAUDE.md "$LINK_NAME" )
    ok "$LINK_NAME was dangling; backed up to $backup and recreated"
  fi

  # Siblings left by a prior --target
  for sib in CLAUDE.md AGENTS.md QWEN.md; do
    [ "$sib" = "$LINK_NAME" ] && continue
    if [ -L "$TARGET/$sib" ] && [ "$(readlink "$TARGET/$sib")" = ".ai/CLAUDE.md" ]; then
      info "$sib still points at .ai/CLAUDE.md from a prior --target; remove by hand if unwanted"
    fi
  done

  step "Hook wiring"
  if [ "$TARGET_AI" = codex ] || [ "$TARGET_AI" = qwen ] || [ "$TARGET_AI" = dsh ]; then
    info "[aicr] $TARGET_AI hooks not wired by aicr; .ai/hooks/ copied but inert"
  else
    mkdir -p "$TARGET/.claude"
  fi
  if [ "$TARGET_AI" = codex ] || [ "$TARGET_AI" = qwen ] || [ "$TARGET_AI" = dsh ]; then
    :
  elif [ -f "$TARGET/.claude/settings.json" ] && grep -q "exclude-guard" "$TARGET/.claude/settings.json"; then
    skip "hooks already wired in .claude/settings.json"
  elif [ -f "$TARGET/.claude/settings.json" ]; then
    info "A .claude/settings.json already exists — merge these hooks in by hand:"
    info "see $REPO/docs/hooks.md"
  else
    cat > "$TARGET/.claude/settings.json" <<'JSON'
{
  "hooks": {
    "SessionStart": [
      {
        "hooks": [
          { "type": "command", "command": ".ai/hooks/tier-context.sh" },
          { "type": "command", "command": ".ai/hooks/context-guard.sh" }
        ]
      }
    ],
    "PreToolUse": [
      {
        "matcher": "Read|Edit|Write",
        "hooks": [{ "type": "command", "command": ".ai/hooks/exclude-guard.sh" }]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Read",
        "hooks": [{ "type": "command", "command": ".ai/hooks/context-guard.sh" }]
      }
    ]
  }
}
JSON
    ok "hooks wired in .claude/settings.json"
  fi

  command -v jq >/dev/null 2>&1 || info "jq not found — exclude-guard.sh will fail open until you install it"

  echo ""
  echo "────────────────────────────────────────────────────────"
  if [ "$MODE" = self ]; then
    echo -e "${BOLD}Done.${RESET} .ai/ regenerated from templates/ + self/."
    echo "  Verify:  $REPO/validate.sh $TARGET"
  else
    echo -e "${BOLD}Next:${RESET}"
    echo "  1. Fill in $TARGET/.ai/CLAUDE.md"
    echo "  2. Set the model tiers in $TARGET/.ai/config"
    echo "  3. Trim $TARGET/.ai/exclusions.md and scope.md to this project"
    echo "  4. Check your work: $REPO/validate.sh $TARGET"
  fi
  exit 0
fi

# ── Mode: --relay ─────────────────────────────────────────────────────────────

if [ "$MODE" = relay ]; then
  RELAY_ROLES=(planner plan-reviewer coder code-reviewer qa committer relay-cleanup)
  ORCH_SRC="$REPO/templates/relay/agents/orchestrator.md"
  CCDIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
  CCDIR="${CCDIR%/}"
  [ -z "$CCDIR" ] && CCDIR="/"
  AGENTS_DIR="$CCDIR/agents"
  ORCH_DEST="$AGENTS_DIR/relay-orchestrator.md"
  PLACEHOLDER="__RELAY_ORCHESTRATOR_MODEL__"
  TMP_ORCH=""
  trap '[ -n "$TMP_ORCH" ] && rm -f "$TMP_ORCH"' EXIT

  echo -e "${BOLD}aicr — installing relay orchestrator + role skills into $CCDIR/${RESET}"
  echo "────────────────────────────────────────────────────────"

  step "Validate"
  T=$(cd "${TARGET:-.}" 2>/dev/null && pwd) || { fail "cannot cd into ${TARGET:-.}"; exit 1; }
  info "project: $T"
  if [ ! -x "$T/.ai/bin/route-tier.sh" ] || [ ! -f "$T/.ai/config" ]; then
    fail "$T has no .ai/bin/route-tier.sh + .ai/config — run ./setup.sh --init first"
    exit 1
  fi
  missing=0
  srcs=("$ORCH_SRC")
  for role in "${RELAY_ROLES[@]}"; do srcs+=("$REPO/templates/relay/skills/role-$role/SKILL.md"); done
  for src in "${srcs[@]}"; do
    [ -f "$src" ] || { fail "missing template: $src"; missing=1; }
  done
  for src in "$REPO/templates/relay/project.md.template" "$REPO/templates/relay/tracker.md.template" "$REPO/templates/relay/bin/relay.sh"; do
    [ -f "$src" ] || { fail "missing template: $src"; missing=1; }
  done
  [ "$missing" -eq 0 ] || exit 1
  ok "project and templates present"

  step "Resolve orchestrator model"
  m=$("$T/.ai/bin/route-tier.sh" --config "$T/.ai/config" --role orchestrator --model); rc=$?
  if [ "$rc" -ne 0 ]; then
    fail "route-tier.sh exited $rc resolving the orchestrator model"; exit 1
  fi
  if [ -z "$m" ]; then
    fail "orchestrator tier has no model — set MODEL_<TIER> in $T/.ai/config"; exit 1
  fi
  if ! [[ $m =~ ^[A-Za-z0-9._-]+$ ]]; then
    fail "resolved model '$m' is not a valid model id"; exit 1
  fi
  ok "orchestrator model: $m"

  step "Render orchestrator"
  mkdir -p "$AGENTS_DIR" || { fail "cannot create $AGENTS_DIR"; exit 1; }
  TMP_ORCH=$(mktemp "$AGENTS_DIR/.orch.XXXXXX") || { fail "mktemp failed in $AGENTS_DIR"; exit 1; }
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line//__CLAUDE_CONFIG_DIR__/$CCDIR}"
    if [ "$line" = "model: $PLACEHOLDER" ]; then line="model: $m"; fi
    printf '%s\n' "$line"
  done < "$ORCH_SRC" > "$TMP_ORCH"
  if grep -q "$PLACEHOLDER" "$TMP_ORCH"; then
    fail "placeholder still present after render"; exit 1
  fi
  if grep -qF '__CLAUDE_CONFIG_DIR__' "$TMP_ORCH"; then
    fail "CLAUDE_CONFIG_DIR placeholder still present after render"; exit 1
  fi
  if ! sed -n '1,10p' "$TMP_ORCH" | grep -qxF "model: $m"; then
    fail "model line not found in rendered frontmatter"; exit 1
  fi
  ok "rendered to temp file"

  ts=$(date +%Y%m%d%H%M%S)
  bak_path() {
    local p="$1.bak.$ts"
    [ -e "$p" ] && p="$1.bak.$ts-$$"
    echo "$p"
  }

  step "Role skills"
  for role in "${RELAY_ROLES[@]}"; do
    src="$REPO/templates/relay/skills/role-$role/SKILL.md"
    dstdir="$CCDIR/skills/role-$role"
    dst="$dstdir/SKILL.md"
    mkdir -p "$dstdir" || { fail "cannot create $dstdir"; continue; }
    if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
      skip "role-$role up to date"
    elif [ -f "$dst" ]; then
      bak=$(bak_path "$dst")
      if cp "$dst" "$bak" && cp "$src" "$dst"; then
        ok "role-$role updated (backup: $bak)"
      else
        fail "role-$role update failed"
      fi
    elif cp "$src" "$dst"; then
      ok "role-$role installed"
    else
      fail "role-$role install failed"
    fi
  done

  step "Orchestrator"
  if [ -f "$ORCH_DEST" ] && cmp -s "$TMP_ORCH" "$ORCH_DEST"; then
    rm -f "$TMP_ORCH"; TMP_ORCH=""
    skip "relay-orchestrator.md up to date"
  elif [ -f "$ORCH_DEST" ]; then
    bak=$(bak_path "$ORCH_DEST")
    if cp "$ORCH_DEST" "$bak" && mv "$TMP_ORCH" "$ORCH_DEST"; then
      TMP_ORCH=""
      ok "relay-orchestrator.md updated (backup: $bak)"
    else
      fail "relay-orchestrator.md update failed"
    fi
  elif mv "$TMP_ORCH" "$ORCH_DEST"; then
    TMP_ORCH=""
    ok "relay-orchestrator.md installed"
  else
    fail "relay-orchestrator.md install failed"
  fi

  step "Verify"
  if sed -n '1,10p' "$ORCH_DEST" 2>/dev/null | grep -qxF "model: $m" && ! grep -q "$PLACEHOLDER" "$ORCH_DEST"; then
    ok "relay-orchestrator.md has model: $m"
  else
    fail "relay-orchestrator.md failed verification"
  fi
  for role in "${RELAY_ROLES[@]}"; do
    src="$REPO/templates/relay/skills/role-$role/SKILL.md"
    dst="$CCDIR/skills/role-$role/SKILL.md"
    if [ -s "$dst" ] && cmp -s "$src" "$dst"; then
      ok "role-$role verified"
    else
      fail "role-$role failed verification"
    fi
  done

  step "Project scaffold"
  name=$(basename "$T"); root=$T
  RELAY_DIR="$T/.ai/relay"
  if mkdir -p "$RELAY_DIR"; then
    shopt -u patsub_replacement 2>/dev/null || true
    for pair in project.md.template:project.md tracker.md.template:tracker.md; do
      src="$REPO/templates/relay/${pair%%:*}"; dest="${pair##*:}"
      if [ -e "$RELAY_DIR/$dest" ]; then
        info "exists at $RELAY_DIR/$dest; keeping (delete to regenerate)"
        continue
      fi
      c=$(<"$src"); c=${c//__PROJECT_NAME__/$name}; c=${c//__PROJECT_ROOT__/$root}
      if printf '%s\n' "$c" > "$RELAY_DIR/$dest"; then
        ok "scaffolded $RELAY_DIR/$dest"
      else
        fail "cannot write $RELAY_DIR/$dest"
      fi
    done
    for dest in project.md tracker.md; do
      f="$RELAY_DIR/$dest"
      if [ -s "$f" ] && ! grep -qE '__(PROJECT_NAME|PROJECT_ROOT)__' "$f"; then
        ok "$dest verified"
      else
        fail "scaffold produced stale/empty $dest"
      fi
    done
    mkdir -p "$RELAY_DIR/bin"
    rsrc="$REPO/templates/relay/bin/relay.sh"; rdst="$RELAY_DIR/bin/relay.sh"
    if [ -e "$rdst" ] && cmp -s "$rsrc" "$rdst"; then
      skip "$rdst up to date"
    else
      if [ -e "$rdst" ]; then
        rbak=$(bak_path "$rdst")
        if cp "$rdst" "$rbak"; then info "backed up to $rbak"; else fail "cannot back up $rdst"; fi
      fi
      if cp "$rsrc" "$rdst"; then ok "installed $rdst"; else fail "cannot write $rdst"; fi
    fi
    chmod +x "$rdst" || fail "cannot chmod $rdst"
    GI="$T/.gitignore"
    for entry in .ai/relay/run.log .ai/relay/CHANGES.md; do
      if [ -f "$GI" ] && grep -Fqx "$entry" "$GI"; then
        skip ".gitignore already lists $entry"
      elif { [ ! -s "$GI" ] || [ -z "$(tail -c1 "$GI")" ] || echo >> "$GI"; } && printf '%s\n' "$entry" >> "$GI"; then
        ok ".gitignore: added $entry"
      else
        fail "cannot update $GI"
      fi
    done
  else
    fail "cannot create $RELAY_DIR"
  fi

  legacy="$AGENTS_DIR/relay-orchestrator-lite.md"
  if [ -f "$legacy" ]; then
    echo -e "  ${YELLOW}⚠${RESET} warning: legacy relay-orchestrator-lite.md present at $legacy — safe to delete (lite is now AICR_RELAY_PROFILE=lite)"
  fi

  echo ""
  echo "────────────────────────────────────────────────────────"
  echo -e "${BOLD}Results: ${GREEN}$PASS done${RESET}  ${YELLOW}$SKIP skipped${RESET}  ${RED}$FAIL failed${RESET}"
  [ "$FAIL" -gt 0 ] && exit 1
  exit 0
fi

# ── Mode: --tools ─────────────────────────────────────────────────────────────

echo -e "${BOLD}aicr — token optimization tooling for Claude Code${RESET}"
echo "────────────────────────────────────────────────────────"

for c in node python3; do
  command -v "$c" >/dev/null 2>&1 || { fail "Required: $c not found."; exit 1; }
done

node_ver=$(node --version | tr -d 'v' | cut -d. -f1)
[ "$node_ver" -lt 18 ] && { fail "Node >=18 required (found $(node --version))"; exit 1; }

py_ver=$(python3 --version | grep -oE '[0-9]+\.[0-9]+' | head -1)
py_major=${py_ver%%.*}; py_minor=${py_ver##*.}
if [ "$py_major" -lt 3 ] || { [ "$py_major" -eq 3 ] && [ "$py_minor" -lt 10 ]; }; then
  fail "Python >=3.10 required (found $py_ver)"; exit 1
fi
info "Node $(node --version)  Python $py_ver"

# Snapshot settings.json so a bad mutation is always recoverable, and so we can
# tell whether a third-party installer clobbered hooks that were already there.
HOOKS_BEFORE=0
backup_settings() {
  [ -f "$SETTINGS" ] || return 0
  cp "$SETTINGS" "${SETTINGS}.bak.$(date +%s)"
  HOOKS_BEFORE=$(grep -c '"type": *"command"' "$SETTINGS" 2>/dev/null || echo 0)
}

# Generic integrity check: valid JSON, and no pre-existing hook silently dropped.
# Deliberately not tied to any specific hook — this runs on other people's machines.
verify_settings() {
  [ -f "$SETTINGS" ] || return 0
  if command -v jq >/dev/null 2>&1 && ! jq -e . "$SETTINGS" >/dev/null 2>&1; then
    fail "settings.json is no longer valid JSON — restore from ${SETTINGS}.bak.*"
    return 1
  fi
  local after
  after=$(grep -c '"type": *"command"' "$SETTINGS" 2>/dev/null || echo 0)
  if [ "$after" -lt "$HOOKS_BEFORE" ]; then
    fail "hook count dropped ($HOOKS_BEFORE -> $after) — restore from ${SETTINGS}.bak.*"
    return 1
  fi
  ok "settings.json intact ($after hooks)"
}

# curl | bash is how these projects ship. Make it a visible decision, not a default.
#
# The upstream projects (Caveman, codebase-memory-mcp, ...) ship from `main`,
# so we cannot pin a stable commit sha at authoring time without going stale on
# every upstream fix. Compromise: download to a temp file, show sha256 + size +
# head + tail, confirm again with the content in front of the user, then run.
# Supplies the visibility a pin would have given; the user still owns the
# decision. For hash-locked installs, override by downloading manually and
# verifying against a known sha before running.
run_remote_installer() {
  local name="$1" url="$2"
  info "Installer: $url"
  if ! confirm "Fetch the $name install script for review?"; then
    skip "$name skipped by user"
    return 1
  fi
  local tmp
  tmp=$(mktemp -t "aicr-install-XXXXXX.sh") || { fail "mktemp failed"; return 1; }
  if ! curl -fsSL "$url" -o "$tmp"; then
    fail "download failed: $url"
    rm -f "$tmp"
    return 1
  fi
  local bytes lines sha
  bytes=$(wc -c < "$tmp" | tr -d ' ')
  lines=$(wc -l < "$tmp" | tr -d ' ')
  if command -v sha256sum >/dev/null 2>&1; then
    sha=$(sha256sum "$tmp" | awk '{print $1}')
  elif command -v shasum >/dev/null 2>&1; then
    sha=$(shasum -a 256 "$tmp" | awk '{print $1}')
  else
    sha="(no sha256sum/shasum available)"
  fi
  echo
  echo "---- $name installer preview ----"
  echo "url:    $url"
  echo "bytes:  $bytes"
  echo "lines:  $lines"
  echo "sha256: $sha"
  echo "---- first 20 lines ----"
  head -20 "$tmp"
  echo "---- last 10 lines ----"
  tail -10 "$tmp"
  echo "---- end preview ----"
  echo
  if ! confirm "Execute this script?"; then
    skip "$name execution declined after preview"
    rm -f "$tmp"
    return 1
  fi
  bash "$tmp"
  local rc=$?
  rm -f "$tmp"
  return "$rc"
}

step "RTK — CLI output compression"
if $SKIP_RTK; then
  skip "RTK skipped (--compression=$COMPRESSION)"
else
  if command -v rtk >/dev/null 2>&1; then
    info "rtk $(rtk --version 2>/dev/null | head -1) present"
  else
    if command -v brew >/dev/null 2>&1; then
      brew install rtk-ai/tap/rtk 2>&1 | grep -E "^(==>|Error)" || true
    else
      fail "RTK installs via Homebrew, which was not found. See docs/token-optimization.md."
    fi
  fi
  if command -v rtk >/dev/null 2>&1; then
    if [ -f "$SETTINGS" ] && grep -q '"rtk' "$SETTINGS"; then
      skip "RTK hook already in settings.json"
    else
      backup_settings
      if rtk init -g; then ok "RTK hook added"; verify_settings; else fail "rtk init -g failed"; fi
    fi
  fi
fi

step "Caveman — output verbosity reduction"
if [ -f "$HOME/.claude/skills/caveman.md" ]; then
  skip "Caveman already installed"
elif run_remote_installer "Caveman" \
      "https://raw.githubusercontent.com/JuliusBrussee/caveman/main/install.sh"; then
  ok "Caveman installed — enable with /caveman in a session"
fi

step "codebase-memory-mcp — AST knowledge graph"
if command -v codebase-memory-mcp >/dev/null 2>&1 || [ -f "$HOME/.local/bin/codebase-memory-mcp" ]; then
  skip "codebase-memory-mcp already installed"
else
  backup_settings
  if run_remote_installer "codebase-memory-mcp" \
      "https://raw.githubusercontent.com/DeusData/codebase-memory-mcp/main/install.sh"; then
    ok "installed — restart Claude Code, then ask it to index a repo"
    verify_settings
  fi
fi

step "Headroom — context compression proxy"
if $SKIP_HEADROOM; then
  skip "Headroom skipped (--compression=$COMPRESSION)"
elif command -v headroom >/dev/null 2>&1; then
  info "headroom already present"
else
  # PEP 668 marks many system Pythons as externally managed; pipx is the clean path.
  if command -v pipx >/dev/null 2>&1; then
    pipx install "headroom-ai[all]" && ok "headroom-ai installed via pipx" || fail "pipx install failed"
  elif pip install "headroom-ai[all]" --quiet 2>/dev/null; then
    ok "headroom-ai installed via pip"
  else
    fail "pip refused (likely PEP 668). Install pipx, or re-run with --compression rtk."
    SKIP_HEADROOM=true
  fi
fi
if ! $SKIP_HEADROOM && command -v headroom >/dev/null 2>&1; then
  if confirm "Wrap the claude binary with headroom? (reverse: headroom unwrap claude)"; then
    headroom wrap claude && ok "Headroom active — monitor with: headroom dashboard"
  else
    skip "headroom wrap declined"
  fi
fi

step "context-mode — tool output sandboxing"
info "Installs through Claude Code's plugin system. Run these in a session:"
echo ""
echo -e "    ${BOLD}/plugin marketplace add mksglu/context-mode${RESET}"
echo -e "    ${BOLD}/plugin install context-mode@context-mode${RESET}"
echo ""
info "Verify with: /context-mode:ctx-doctor"

echo ""
echo "────────────────────────────────────────────────────────"
echo -e "${BOLD}Results: ${GREEN}$PASS done${RESET}  ${YELLOW}$SKIP skipped${RESET}  ${RED}$FAIL failed${RESET}"
[ -f "${SETTINGS}.bak."* ] 2>/dev/null && info "Backups: ${SETTINGS}.bak.*"
[ "$FAIL" -gt 0 ] && exit 1
exit 0
