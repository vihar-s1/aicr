#!/usr/bin/env bash
# Tests for `setup.sh --relay`. Every case runs against a throwaway HOME.
cd "$(dirname "$0")/../.." || exit 1
REPO=$(pwd)
. tests/bin/_lib.sh

REAL_HOME=$HOME
REAL_ORCH="$REAL_HOME/.claude/agents/relay-orchestrator.md"
real_sig() { [ -f "$REAL_ORCH" ] && { stat -f '%m' "$REAL_ORCH" 2>/dev/null || stat -c '%Y' "$REAL_ORCH"; cksum < "$REAL_ORCH"; } || echo absent; }
REAL_BEFORE=$(real_sig)

ROLES="planner plan-reviewer coder code-reviewer qa committer relay-cleanup"
WORK=$(mktemp -d)
MOVED_TPL=""
restore_tpl() { [ -n "$MOVED_TPL" ] && [ -f "$MOVED_TPL.hidden" ] && mv "$MOVED_TPL.hidden" "$MOVED_TPL"; MOVED_TPL=""; }
trap 'restore_tpl; rm -rf "$WORK" "$FIXTURES"' EXIT

new_env() { # sets HOME and PROJ fresh; project initialised with models filled in
  rm -rf "$WORK/home" "$WORK/proj"; mkdir -p "$WORK/home" "$WORK/proj"
  export HOME="$WORK/home"; PROJ="$WORK/proj"
  ./setup.sh --init "$PROJ" >/dev/null 2>&1
  sed -i.orig -e 's/^MODEL_FAST=.*/MODEL_FAST=haiku/' -e 's/^MODEL_BALANCED=.*/MODEL_BALANCED=sonnet/' \
      -e 's/^MODEL_DEEP=.*/MODEL_DEEP=opus/' "$PROJ/.ai/config" && rm -f "$PROJ/.ai/config.orig"
}
relay() { # args... ; sets OUT (stdout+stderr) and RC
  OUT=$(./setup.sh --relay "$@" 2>&1); RC=$?
}
baks() { find "$HOME/.claude" -name '*.bak.*' 2>/dev/null | wc -l | tr -d ' '; }
snapshot() { find "$HOME" -type f -exec cksum {} + 2>/dev/null | sort; }

# a. fresh install
new_env
expect=$("$PROJ/.ai/bin/route-tier.sh" --config "$PROJ/.ai/config" --role orchestrator --model)
relay "$PROJ"
assert_eq "a: exit 0" 0 "$RC"
for r in $ROLES; do
  cmp -s "templates/relay/skills/role-$r/SKILL.md" "$HOME/.claude/skills/role-$r/SKILL.md"
  assert_eq "a: role-$r installed" 0 "$?"
done
ORCH="$HOME/.claude/agents/relay-orchestrator.md"
assert_eq "a: orchestrator model line" 1 "$(sed -n '1,10p' "$ORCH" | grep -cxF "model: $expect")"
assert_eq "a: no placeholder" 0 "$(grep -c __RELAY_ORCHESTRATOR_MODEL__ "$ORCH")"
assert_eq "a: no temp files left" 0 "$(find "$HOME/.claude/agents" -name '.orch.*' | wc -l | tr -d ' ')"
# k. settings.json untouched
assert_eq "k: settings.json not created" absent "$([ -e "$HOME/.claude/settings.json" ] && echo present || echo absent)"

# b. rerun no-op
before=$(snapshot)
relay "$PROJ"
assert_eq "b: rerun exit 0" 0 "$RC"
assert_eq "b: no backups" 0 "$(baks)"
assert_eq "b: tree unchanged" "$before" "$(snapshot)"

# c. differing orchestrator
echo "stale" > "$ORCH"
relay "$PROJ"
assert_eq "c: exit 0" 0 "$RC"
assert_eq "c: one backup" 1 "$(ls "$HOME/.claude/agents" | grep -c '^relay-orchestrator\.md\.bak\.')"
assert_eq "c: replaced" 1 "$(sed -n '1,10p' "$ORCH" | grep -cxF "model: $expect")"
assert_eq "c: backup holds old content" stale "$(cat "$HOME"/.claude/agents/relay-orchestrator.md.bak.*)"

# d. customized skill
echo "custom" >> "$HOME/.claude/skills/role-coder/SKILL.md"
relay "$PROJ"
assert_eq "d: exit 0" 0 "$RC"
assert_eq "d: skill backup" 1 "$(ls "$HOME/.claude/skills/role-coder" | grep -c '^SKILL\.md\.bak\.')"
cmp -s templates/relay/skills/role-coder/SKILL.md "$HOME/.claude/skills/role-coder/SKILL.md"
assert_eq "d: skill restored" 0 "$?"

# j. backup naming
assert_eq "j: no .bak*.md names" 0 "$(find "$HOME/.claude" -name '*.bak*.md' | wc -l | tr -d ' ')"

# e. missing .ai
new_env; rm -rf "$PROJ/.ai"
before=$(snapshot)
relay "$PROJ"
assert_eq "e: nonzero exit" 1 "$([ "$RC" -ne 0 ] && echo 1 || echo 0)"
assert_eq "e: HOME untouched" "$before" "$(snapshot)"
assert_eq "e: no .claude in HOME" absent "$([ -e "$HOME/.claude" ] && echo present || echo absent)"

# f. relative and absolute DIR
new_env
( cd "$PROJ" && "$REPO/setup.sh" --relay . >/dev/null 2>&1 ); assert_eq "f: relative DIR" 0 "$?"
assert_eq "f: relative installed" 1 "$([ -f "$HOME/.claude/agents/relay-orchestrator.md" ] && echo 1 || echo 0)"
new_env
( cd "$WORK" && "$REPO/setup.sh" --relay "$PROJ" >/dev/null 2>&1 ); assert_eq "f: absolute DIR" 0 "$?"
assert_eq "f: absolute installed" 1 "$([ -f "$HOME/.claude/agents/relay-orchestrator.md" ] && echo 1 || echo 0)"
relay "$PROJ"
assert_eq "f: prints resolved path" 1 "$(printf '%s' "$OUT" | grep -c "project: $(cd "$PROJ" && pwd)")"

# g. no RELAY_ORCHESTRATOR -> BALANCED default works
new_env
sed -i.orig '/^RELAY_ORCHESTRATOR=/d' "$PROJ/.ai/config" && rm -f "$PROJ/.ai/config.orig"
relay "$PROJ"
assert_eq "g: default tier exit 0" 0 "$RC"
assert_eq "g: BALANCED model" 1 "$(sed -n '1,10p' "$HOME/.claude/agents/relay-orchestrator.md" | grep -cxF 'model: sonnet')"
# g2. blank model -> fail, no write
new_env
sed -i.orig 's/^MODEL_BALANCED=.*/MODEL_BALANCED=/' "$PROJ/.ai/config" && rm -f "$PROJ/.ai/config.orig"
before=$(snapshot)
relay "$PROJ"
assert_eq "g2: blank model fails" 1 "$([ "$RC" -ne 0 ] && echo 1 || echo 0)"
assert_eq "g2: HOME untouched" "$before" "$(snapshot)"
assert_eq "g2: no .claude dir" absent "$([ -e "$HOME/.claude" ] && echo present || echo absent)"
# g3. model with whitespace/invalid chars -> fail
new_env
sed -i.orig 's/^MODEL_BALANCED=.*/MODEL_BALANCED="a b"/' "$PROJ/.ai/config" && rm -f "$PROJ/.ai/config.orig"
relay "$PROJ"
assert_eq "g3: invalid model fails" 1 "$([ "$RC" -ne 0 ] && echo 1 || echo 0)"
assert_eq "g3: nothing installed" absent "$([ -e "$HOME/.claude" ] && echo present || echo absent)"

# h. legacy lite file
new_env
mkdir -p "$HOME/.claude/agents"; echo legacy > "$HOME/.claude/agents/relay-orchestrator-lite.md"
relay "$PROJ"
assert_eq "h: exit 0" 0 "$RC"
assert_eq "h: warning names path" 1 "$(printf '%s' "$OUT" | grep -c 'relay-orchestrator-lite.md')"
assert_eq "h: legacy kept" legacy "$(cat "$HOME/.claude/agents/relay-orchestrator-lite.md")"

# k. settings.json still untouched
assert_eq "k: settings.json absent after h" absent "$([ -e "$HOME/.claude/settings.json" ] && echo present || echo absent)"

# s. project scaffold
new_env
relay "$PROJ"
assert_eq "s-a: exit 0" 0 "$RC"
for f in project.md tracker.md; do
  assert_eq "s-a: $f rendered" 1 "$([ -s "$PROJ/.ai/relay/$f" ] && echo 1 || echo 0)"
  assert_eq "s-a: $f no tokens" 0 "$(grep -cE '__[A-Z_]+__' "$PROJ/.ai/relay/$f")"
done
assert_eq "s-b: project name substituted" 1 "$(grep -cF "# Relay project context — $(basename "$PROJ")" "$PROJ/.ai/relay/project.md")"
assert_eq "s-b: root substituted" 1 "$(grep -cF "<tracker_path>\` = \`$PROJ/.ai/relay/tracker.md\`" "$PROJ/.ai/relay/project.md")"
assert_eq "s-b: attribution literal" 1 "$(grep -cxF 'Co-Authored-By: Claude Opus 4.7 <noreply@anthropic.com>' "$PROJ/.ai/relay/project.md")"
assert_eq "s-a: no template mirror" 0 "$(ls "$PROJ/.ai/relay" | grep -c template)"

echo "SENTINEL" >> "$PROJ/.ai/relay/project.md"
sig=$(cksum "$PROJ/.ai/relay/project.md" "$PROJ/.ai/relay/tracker.md")
relay "$PROJ"
assert_eq "s-c: rerun exit 0" 0 "$RC"
assert_eq "s-c: files byte-identical" "$sig" "$(cksum "$PROJ/.ai/relay/project.md" "$PROJ/.ai/relay/tracker.md")"
assert_eq "s-c: sentinel survived" 1 "$(grep -c SENTINEL "$PROJ/.ai/relay/project.md")"
assert_eq "s-c: keep message" 2 "$(printf '%s' "$OUT" | grep -c 'keeping (delete to regenerate)')"
assert_eq "s-c: no relay backups" 0 "$(find "$PROJ/.ai/relay" -name '*.bak*' | wc -l | tr -d ' ')"

new_env
TPL="$REPO/templates/relay/tracker.md.template"
MOVED_TPL="$TPL"; mv "$TPL" "$TPL.hidden"
relay "$PROJ"
restore_tpl
assert_eq "s-d: missing template fails" 1 "$([ "$RC" -ne 0 ] && echo 1 || echo 0)"
assert_eq "s-d: names template" 1 "$(printf '%s' "$OUT" | grep -c 'missing template: .*tracker.md.template')"
assert_eq "s-d: nothing scaffolded" absent "$([ -e "$PROJ/.ai/relay" ] && echo present || echo absent)"
assert_eq "s-d: template restored" 1 "$([ -f "$TPL" ] && echo 1 || echo 0)"

new_env
SP="$WORK/my proj & co"
mkdir -p "$SP"; ./setup.sh --init "$SP" >/dev/null 2>&1
sed -i.orig -e 's/^MODEL_BALANCED=.*/MODEL_BALANCED=sonnet/' "$SP/.ai/config" && rm -f "$SP/.ai/config.orig"
relay "$SP"
assert_eq "s-e: space dir exit 0" 0 "$RC"
assert_eq "s-e: name with space" 1 "$(grep -cF '# Relay project context — my proj & co' "$SP/.ai/relay/project.md")"
assert_eq "s-e: root with space" 1 "$(grep -cF "<project_root>\` = \`$SP\`" "$SP/.ai/relay/project.md")"
assert_eq "s-e: no tokens" 0 "$(grep -cE '__[A-Z_]+__' "$SP/.ai/relay/project.md" "$SP/.ai/relay/tracker.md" | grep -vc ':0$')"

# s-f: patsub_replacement safety
rm -f "$SP/.ai/relay/project.md" "$SP/.ai/relay/tracker.md"
relay "$SP"
assert_eq "s-f: exit 0" 0 "$RC"
assert_eq "s-f: ampersand literal" 1 "$(grep -cF '# Relay project context — my proj & co' "$SP/.ai/relay/project.md")"
relay "$SP"
assert_eq "s-f: rerun exit 0" 0 "$RC"
assert_eq "s-f: ampersand literal after rerun" 1 "$(grep -cF '# Relay project context — my proj & co' "$SP/.ai/relay/project.md")"

# s-g: verify-grep narrowed
new_env
relay "$PROJ"
assert_eq "s-g: scaffold exit 0" 0 "$RC"
echo 'arbitrary __USER_CUSTOM__ token' >> "$PROJ/.ai/relay/project.md"
relay "$PROJ"
assert_eq "s-g: rerun exit 0" 0 "$RC"
assert_eq "s-g: no stale failure" 0 "$(printf '%s' "$OUT" | grep -c 'scaffold produced stale/empty')"

# s-h: .gitignore entries
new_env
relay "$PROJ"
assert_eq "s-h: exit 0" 0 "$RC"
assert_eq "s-h: .gitignore exists" 1 "$([ -f "$PROJ/.gitignore" ] && echo 1 || echo 0)"
for e in .ai/relay/run.log .ai/relay/CHANGES.md; do
  grep -Fxq "$e" "$PROJ/.gitignore"; assert_eq "s-h: has $e" 0 "$?"
done
relay "$PROJ"
assert_eq "s-h: rerun exit 0" 0 "$RC"
for e in .ai/relay/run.log .ai/relay/CHANGES.md; do
  assert_eq "s-h: $e once" 1 "$(grep -Fxc "$e" "$PROJ/.gitignore")"
done
new_env
printf '# existing' > "$PROJ/.gitignore"
relay "$PROJ"
assert_eq "s-h: preexisting exit 0" 0 "$RC"
assert_eq "s-h: sentinel preserved" 1 "$(grep -Fxc '# existing' "$PROJ/.gitignore")"
for e in .ai/relay/run.log .ai/relay/CHANGES.md; do
  assert_eq "s-h: preexisting appended $e" 1 "$(grep -Fxc "$e" "$PROJ/.gitignore")"
done

# r. relay.sh driver install
new_env
relay "$PROJ"
RS="$PROJ/.ai/relay/bin/relay.sh"
assert_eq "r-a: relay.sh exists" 1 "$([ -f "$RS" ] && echo 1 || echo 0)"
assert_eq "r-a: relay.sh executable" 1 "$([ -x "$RS" ] && echo 1 || echo 0)"
cmp -s templates/relay/bin/relay.sh "$RS"; assert_eq "r-a: matches template" 0 "$?"
relay "$PROJ"
assert_eq "r-b: rerun exit 0" 0 "$RC"
cmp -s templates/relay/bin/relay.sh "$RS"; assert_eq "r-b: still matches" 0 "$?"
assert_eq "r-b: no bak" 0 "$(find "$PROJ/.ai/relay/bin" -name '*.bak*' | wc -l | tr -d ' ')"
echo "# drift" >> "$RS"
relay "$PROJ"
assert_eq "r-c: exit 0" 0 "$RC"
assert_eq "r-c: bak created" 1 "$(find "$PROJ/.ai/relay/bin" -name 'relay.sh.bak.*' | wc -l | tr -d ' ')"
cmp -s templates/relay/bin/relay.sh "$RS"; assert_eq "r-c: restored" 0 "$?"
assert_eq "r-c: executable" 1 "$([ -x "$RS" ] && echo 1 || echo 0)"

# i. real HOME untouched
export HOME="$REAL_HOME"
assert_eq "i: real HOME orchestrator unchanged" "$REAL_BEFORE" "$(real_sig)"

finish
