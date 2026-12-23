#!/usr/bin/env bash
# relay.sh - bash driver for the relay cycle loop (Phase a: mock dispatch only).
#
# Usage:
#   relay.sh [--hours N] [--project <path/to/project.md>]
#   relay.sh <path/to/project.md>
#
# Mirrors the loop in agents/orchestrator.md without an LLM: each cycle dispatches
# planner, plan_reviewer, coder, code_reviewer, qa, committer in that order and
# reads each role's result from a fixture file:
#
#   $RELAY_MOCK_DIR/c<n>/<role>.json
#
# Phase (a) has NO live dispatch. Without RELAY_MOCK_DIR the driver exits 7.
# After any stop reason except fatal_context, a cleanup role is dispatched once
# ($RELAY_MOCK_DIR/c<N>/cleanup.json, N = final cycle).
#
# Stop reasons: planner_done | duration_cap | three_failed_cycles | fatal_context
#
# Exit codes:
#   0   run finished; final JSON printed on stdout
#   2   usage error or project.md unreadable / required placeholder missing
#   3   jq not installed
#   7   Phase (a) not installed: no RELAY_MOCK_DIR, live dispatch is not
#       implemented. NOTE: route-tier.sh also uses exit 7 for its own error.
#       The overlap is acceptable for Phase (a) scaffolding because relay.sh
#       never calls route-tier.sh yet and the stderr message differs.
#   9   invalid role name (outside the fixed role set)
#   10  fixture missing or not valid JSON (role failure)
#   11  cleanup role JSON lacks .status (CLEANUP_FAIL missing_status)
#   12  planner role JSON lacks planner_done:true AND non-empty .feature (PLANNER_FAIL missing_plan_fields)
#   13  plan_reviewer role JSON lacks .verdict (PLAN_REVIEWER_FAIL missing_verdict)
#   14  code_reviewer role JSON lacks .verdict (CODE_REVIEWER_FAIL missing_verdict)
#   15  qa role JSON lacks .status (QA_FAIL missing_status)
#   16  committer role JSON lacks .status (COMMITTER_FAIL missing_status)
#
# Environment:
#   RELAY_MOCK_DIR   directory of fixtures; enables mock dispatch.
#   RELAY_FAKE_NOW   unix time used as "now" by the pre-dispatch guards. It is
#                    honored ONLY when RELAY_MOCK_DIR is also set; otherwise it
#                    is silently ignored so real guards keep working. Run start
#                    and cycle start are always taken from the real clock, so
#                    a fake value in the future simulates elapsed time.
#
# ROLE_ROUTE: the orchestrator logs "ROLE_ROUTE <role> <profile> <tier> <model>"
# before each role, from route-tier.sh. Mock mode does NOT emit ROLE_ROUTE
# because Phase (a) never calls route-tier.sh. Phase (b) will add ROLE_ROUTE
# emission before each role call in role_dispatch.
#
# Not modelled in Phase (a): fix passes (<fix_pass_limit> is read but a rejected
# review or failed QA fails the cycle outright) and the cycle-end verification
# suite (<cmd_test*>, <cmd_typecheck> are read for Phase (b) use).

set -euo pipefail
export LC_ALL=C
export LANG=C

ROLES=(planner plan_reviewer coder code_reviewer qa committer)
VALID_ROLES=" planner plan_reviewer coder code_reviewer qa committer cleanup "
# Pre-dispatch cycle cap (minutes). orchestrator.md aborts at 85, ahead of its 90-min hard cap.
CYCLE_CAP_MIN=85
FAILED_CYCLE_LIMIT=3

PROJECT_MD=""
DURATION_HOURS=8

# Values read from project.md.
P_PROJECT_ROOT="" P_TRACKER_PATH="" P_RUN_LOG_PATH="" P_CHANGES_LOG_PATH=""
P_FIX_PASS_LIMIT="" P_CLEANUP_MODE="" P_CMD_TEST="" P_CMD_TEST_UNIT="" P_CMD_TYPECHECK=""

# Run state.
RUN_START_UNIX=0 CYCLE_START_UNIX=0 HEAD_BEFORE="" HEAD_AFTER=""
STOP_REASON="" CYCLES_RUN=0 LAST_CYCLE=0 CONSECUTIVE_FAILED=0
CYCLE_RESULT=""   # shipped | failed | stop
ROLE_OUT=""       # JSON returned by the last role_dispatch
CLEANUP_STATUS="skipped" CLEANUP_MODE_OUT="" CLEANUP_BACKUP="null" CLEANUP_REASON=""

die() { # code message
  printf 'relay.sh: %s\n' "$2" >&2
  exit "$1"
}

real_now_unix() { date -u +%s; }

# now_unix: current time for guards. RELAY_FAKE_NOW applies ONLY when
# RELAY_MOCK_DIR is also set, so a stray export can never defeat real guards.
now_unix() {
  if [ -n "${RELAY_FAKE_NOW:-}" ] && [ -n "${RELAY_MOCK_DIR:-}" ]; then
    printf '%s\n' "$RELAY_FAKE_NOW"
  else
    real_now_unix
  fi
}

# validate_numeric_hours: DURATION_HOURS must be a positive decimal <= 168 (1, 1.5; not .5 or 5.).
validate_numeric_hours() {
  local v="$DURATION_HOURS"
  local max_hours=168
  [[ $v =~ ^[0-9]+(\.[0-9]+)?$ ]] && awk -v h="$v" -v m="$max_hours" 'BEGIN{exit !(h+0>0 && h+0<=m)}' \
    || die 2 "--hours must be a positive number <= $max_hours (e.g. 1 or 1.5): $v"
}

# validate_fake_now: when set, RELAY_FAKE_NOW must be a non-negative integer (checked even without RELAY_MOCK_DIR).
validate_fake_now() {
  [ -n "${RELAY_FAKE_NOW:-}" ] || return 0
  local v="$RELAY_FAKE_NOW"
  [[ $v =~ ^[0-9]+$ ]] || die 2 "RELAY_FAKE_NOW must be a non-negative integer: $v"
}

now_iso() { date -u +%FT%TZ; }

# append_run_log <cycle> <event> [args...]
# Line shape: <ISO-UTC> c<n> <EVENT> [<role> [<args>]]
append_run_log() {
  local cycle="$1" event="$2"
  shift 2
  local line
  line="$(now_iso) c${cycle} ${event}"
  if [ "$#" -gt 0 ]; then line="$line $*"; fi
  printf '%s\n' "$line" >>"$P_RUN_LOG_PATH"
}

usage() {
  die 2 "usage: relay.sh [--hours N] [--project <project.md>] | relay.sh <project.md>"
}

# read_project_md <key>: print the value of `<key>` = `value` from project.md.
read_project_md() {
  local key="$1" pat
  pat='^[- ]*`<'"$key"'>` = `([^`]*)`.*$'
  sed -nE "s/$pat/\1/p" "$PROJECT_MD" | head -n 1
}

# resolve_placeholders <value>: expand <project_root>/<repo_root>, strip "" quotes.
resolve_placeholders() {
  local v="$1"
  v="${v//<project_root>/$P_PROJECT_ROOT}"
  v="${v//<repo_root>/$P_PROJECT_ROOT}"
  if [ "$v" = '""' ]; then v=""; fi
  printf '%s' "$v"
}

load_project() {
  [ -n "$PROJECT_MD" ] || usage
  [ -r "$PROJECT_MD" ] || die 2 "cannot read project file: $PROJECT_MD"
  P_PROJECT_ROOT="$(read_project_md project_root)"
  [ -n "$P_PROJECT_ROOT" ] || die 2 "project.md missing <project_root>"
  P_TRACKER_PATH="$(resolve_placeholders "$(read_project_md tracker_path)")"
  P_RUN_LOG_PATH="$(resolve_placeholders "$(read_project_md run_log_path)")"
  [ -n "$P_RUN_LOG_PATH" ] || die 2 "project.md missing <run_log_path>"
  P_CHANGES_LOG_PATH="$(resolve_placeholders "$(read_project_md changes_log_path)")"
  P_FIX_PASS_LIMIT="$(resolve_placeholders "$(read_project_md fix_pass_limit)")"
  P_FIX_PASS_LIMIT="${P_FIX_PASS_LIMIT:-2}"
  P_CLEANUP_MODE="$(resolve_placeholders "$(read_project_md cleanup_mode)")"
  P_CLEANUP_MODE="${P_CLEANUP_MODE:-dry-run}"
  P_CMD_TEST="$(resolve_placeholders "$(read_project_md cmd_test)")"
  P_CMD_TEST_UNIT="$(resolve_placeholders "$(read_project_md cmd_test_unit)")"
  P_CMD_TYPECHECK="$(resolve_placeholders "$(read_project_md cmd_typecheck)")"
  mkdir -p "$(dirname "$P_RUN_LOG_PATH")"
  touch "$P_RUN_LOG_PATH"
}

git_head() {
  git -C "$P_PROJECT_ROOT" rev-parse HEAD 2>/dev/null || printf 'none'
}

# Next cycle number: last "c<n> CYCLE_START" in run log + 1, else 1.
next_cycle_number() {
  local last
  last="$(grep -E ' c[0-9]+ CYCLE_START' "$P_RUN_LOG_PATH" 2>/dev/null | tail -n 1 |
    sed -nE 's/.* c([0-9]+) CYCLE_START.*/\1/p' || true)"
  printf '%s' "$(( ${last:-0} + 1 ))"
}

# role_dispatch <role> <cycle>: sets ROLE_OUT. Not run in a subshell, so its
# exits terminate the driver. Phase (a): mock fixtures only.
role_dispatch() {
  local role="$1" cycle="$2" file
  case "$VALID_ROLES" in
    *" $role "*) ;;
    *) die 9 "invalid role: $role" ;;
  esac
  [ -n "${RELAY_MOCK_DIR:-}" ] || die 7 "LLM dispatch not implemented in Phase (a); set RELAY_MOCK_DIR"
  file="$RELAY_MOCK_DIR/c${cycle}/${role}.json"
  if [ ! -f "$file" ] || ! jq -e . "$file" >/dev/null 2>&1; then
    append_run_log "$cycle" ROLE_FAIL "$role" fixture_missing_or_invalid
    die 10 "ROLE_FAIL $role fixture_missing_or_invalid ($file)"
  fi
  ROLE_OUT="$(jq -c . "$file")"
}

# pre_dispatch_guard <cycle>: 0 ok, 1 cycle cap hit, 2 run cap hit.
# Script driver aborts eagerly on run-cap; the LLM driver (orchestrator.md §8)
# lets the in-flight cycle finish through the committer. Both surface duration_cap.
pre_dispatch_guard() {
  local now elapsed_min
  now="$(now_unix)"
  if [ $(( now - RUN_START_UNIX )) -ge "$RUN_CAP_S" ]; then return 2; fi
  elapsed_min=$(( (now - CYCLE_START_UNIX) / 60 ))
  if [ "$elapsed_min" -ge "$CYCLE_CAP_MIN" ]; then return 1; fi
  return 0
}

# role_ok <role> <json>: success predicate for a role result.
role_ok() {
  local role="$1" json="$2" expr
  case "$role" in
    planner) expr='true' ;;
    plan_reviewer | code_reviewer) expr='.verdict == "approve"' ;;
    coder) expr='.status == "ok"' ;;
    qa) expr='.status == "pass"' ;;
    committer) expr='.status == "ok"' ;;
    *) die 9 "invalid role: $role" ;;
  esac
  printf '%s' "$json" | jq -e "$expr" >/dev/null 2>&1
}

# run_cycle <cycle>: sets CYCLE_RESULT (shipped|failed|stop) and STOP_REASON.
run_cycle() {
  local cycle="$1" role idx=0 rc
  CYCLE_START_UNIX="$(real_now_unix)"
  append_run_log "$cycle" CYCLE_START
  CYCLE_RESULT="shipped"
  for role in "${ROLES[@]}"; do
    if [ "$idx" -gt 0 ]; then
      rc=0
      pre_dispatch_guard || rc=$?
      if [ "$rc" -eq 2 ]; then
        local now_s; now_s=$(now_unix)
        append_run_log "$cycle" ABORTED duration_cap "elapsed_min=$(((now_s - RUN_START_UNIX)/60))"
        append_run_log "$cycle" CYCLE_END failed
        CYCLE_RESULT="stop"; STOP_REASON="duration_cap"
        return 0
      elif [ "$rc" -eq 1 ]; then
        local now_s; now_s=$(now_unix)
        append_run_log "$cycle" ABORTED cycle_cap_predispatch "${CYCLE_CAP_MIN}min" "elapsed_min=$(((now_s - CYCLE_START_UNIX)/60))"
        append_run_log "$cycle" CYCLE_END failed
        CYCLE_RESULT="failed"
        return 0
      fi
    fi
    idx=$((idx + 1))
    append_run_log "$cycle" ROLE_START "$role"
    role_dispatch "$role" "$cycle"
    if printf '%s' "$ROLE_OUT" | jq -e '.error == "fatal_context"' >/dev/null 2>&1; then
      append_run_log "$cycle" ROLE_FAIL "$role" fatal_context
      append_run_log "$cycle" CYCLE_END failed
      CYCLE_RESULT="stop"; STOP_REASON="fatal_context"
      return 0
    fi
    if [ "$role" = "planner" ] && printf '%s' "$ROLE_OUT" | jq -e '.planner_done == true' >/dev/null 2>&1; then
      append_run_log "$cycle" ROLE_END "$role" planner_done
      append_run_log "$cycle" CYCLE_END planner_done
      CYCLE_RESULT="stop"; STOP_REASON="planner_done"
      return 0
    fi
    if [ "$role" = "planner" ] && ! printf '%s' "$ROLE_OUT" | jq -e '(.feature|type=="string") and (.feature|length>0)' >/dev/null 2>&1; then
      append_run_log "$cycle" ROLE_FAIL planner missing_plan_fields
      append_run_log "$cycle" CYCLE_END failed
      die 12 "PLANNER_FAIL missing_plan_fields"
    fi
    if [ "$role" = "plan_reviewer" ] && ! printf '%s' "$ROLE_OUT" | jq -e 'has("verdict") and (.verdict|type=="string") and (.verdict|length>0)' >/dev/null 2>&1; then
      append_run_log "$cycle" ROLE_FAIL plan_reviewer missing_verdict
      append_run_log "$cycle" CYCLE_END failed
      die 13 "PLAN_REVIEWER_FAIL missing_verdict"
    fi
    if [ "$role" = "code_reviewer" ] && ! printf '%s' "$ROLE_OUT" | jq -e 'has("verdict") and (.verdict|type=="string") and (.verdict|length>0)' >/dev/null 2>&1; then
      append_run_log "$cycle" ROLE_FAIL code_reviewer missing_verdict
      append_run_log "$cycle" CYCLE_END failed
      die 14 "CODE_REVIEWER_FAIL missing_verdict"
    fi
    if [ "$role" = "qa" ] && ! printf '%s' "$ROLE_OUT" | jq -e 'has("status") and (.status|type=="string") and (.status|length>0)' >/dev/null 2>&1; then
      append_run_log "$cycle" ROLE_FAIL qa missing_status
      append_run_log "$cycle" CYCLE_END failed
      die 15 "QA_FAIL missing_status"
    fi
    if [ "$role" = "committer" ] && ! printf '%s' "$ROLE_OUT" | jq -e 'has("status") and (.status|type=="string") and (.status|length>0)' >/dev/null 2>&1; then
      append_run_log "$cycle" ROLE_FAIL committer missing_status
      append_run_log "$cycle" CYCLE_END failed
      die 16 "COMMITTER_FAIL missing_status"
    fi
    if role_ok "$role" "$ROLE_OUT"; then
      append_run_log "$cycle" ROLE_END "$role" ok
    else
      append_run_log "$cycle" ROLE_FAIL "$role" "$(printf '%s' "$ROLE_OUT" | jq -r '.reason // .verdict // .status // "failed"')"
      append_run_log "$cycle" CYCLE_END failed
      CYCLE_RESULT="failed"
      return 0
    fi
  done
  HEAD_AFTER="$(printf '%s' "$ROLE_OUT" | jq -r '.head_after // empty')"
  append_run_log "$cycle" CYCLE_END shipped
}

run_cleanup() {
  local cycle="$1" mode status backup
  if [ "$STOP_REASON" = "fatal_context" ]; then
    CLEANUP_STATUS="skipped"; CLEANUP_REASON="fatal_context"
    return 0
  fi
  if [ "$P_CLEANUP_MODE" = "off" ]; then
    CLEANUP_STATUS="skipped"; CLEANUP_REASON="off"; CLEANUP_MODE_OUT="off"
    return 0
  fi
  append_run_log "$cycle" CLEANUP_START "$P_CLEANUP_MODE"
  role_dispatch cleanup "$cycle"
  # Fail fast if cleanup role JSON lacks a usable .status.
  if ! printf '%s' "$ROLE_OUT" | jq -e '(.status|type=="string") and (.status|length>0)' >/dev/null 2>&1; then
    append_run_log "$cycle" CLEANUP_END "$P_CLEANUP_MODE" failed reason=missing_status
    die 11 "CLEANUP_FAIL missing_status"
  fi
  mode="$(printf '%s' "$ROLE_OUT" | jq -r --arg m "$P_CLEANUP_MODE" '.mode // $m')"
  status="$(printf '%s' "$ROLE_OUT" | jq -r '.status')"
  backup="$(printf '%s' "$ROLE_OUT" | jq -c '.backup_branch // null')"
  local reason=""
  case "$status" in
    aborted|failed)
      reason="$(printf '%s' "$ROLE_OUT" | jq -r '.reason // empty' | tr -s '[:space:]' '_' | head -n1)"
      reason="${reason%_}"
      ;;
  esac
  if [ -n "$reason" ]; then
    append_run_log "$cycle" CLEANUP_END "$mode" "$status" "reason=$reason"
  else
    append_run_log "$cycle" CLEANUP_END "$mode" "$status"
  fi
  CLEANUP_REASON="$reason"
  CLEANUP_STATUS="$status"; CLEANUP_MODE_OUT="$mode"; CLEANUP_BACKUP="$backup"
}

emit_final_json() {
  local duration_s head_now
  duration_s=$(( $(real_now_unix) - RUN_START_UNIX ))
  head_now="$(git_head)"
  if [ -z "$HEAD_AFTER" ] || [ "$head_now" != "none" ]; then HEAD_AFTER="$head_now"; fi
  if [ "$CLEANUP_REASON" = "fatal_context" ]; then
    jq -cn --arg s "$STOP_REASON" --argjson c "$CYCLES_RUN" --arg hb "$HEAD_BEFORE" \
      --arg ha "$HEAD_AFTER" --argjson d "$duration_s" \
      '{stop_reason:$s,cycles_attempted:$c,head_before:$hb,head_after:$ha,cleanup:{status:"skipped",reason:"fatal_context"},duration_s:$d}'
  else
    jq -cn --arg s "$STOP_REASON" --argjson c "$CYCLES_RUN" --arg hb "$HEAD_BEFORE" \
      --arg ha "$HEAD_AFTER" --argjson d "$duration_s" --arg m "${CLEANUP_MODE_OUT:-$P_CLEANUP_MODE}" \
      --arg st "$CLEANUP_STATUS" --argjson bb "$CLEANUP_BACKUP" --arg r "$CLEANUP_REASON" \
      '{stop_reason:$s,cycles_attempted:$c,head_before:$hb,head_after:$ha,
        cleanup:({mode:$m,status:$st,backup_branch:$bb} + (if $r == "" then {} else {reason:$r} end)),
        duration_s:$d}'
  fi
}

main() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --project) [ "$#" -ge 2 ] || usage; PROJECT_MD="$2"; shift 2 ;;
      --hours) [ "$#" -ge 2 ] || usage; DURATION_HOURS="$2"; shift 2 ;;
      -h | --help) usage ;;
      -*) usage ;;
      *) PROJECT_MD="$1"; shift ;;
    esac
  done
  command -v jq >/dev/null 2>&1 || die 3 "jq is required"
  validate_numeric_hours
  validate_fake_now
  load_project
  [ -n "${RELAY_MOCK_DIR:-}" ] || die 7 "LLM dispatch not implemented in Phase (a); set RELAY_MOCK_DIR"

  RUN_CAP_S="$(awk -v h="$DURATION_HOURS" 'BEGIN { printf "%d", h * 3600 }')"
  RUN_START_UNIX="$(real_now_unix)"
  HEAD_BEFORE="$(git_head)"
  HEAD_AFTER="$HEAD_BEFORE"

  local cycle rc
  cycle="$(next_cycle_number)"
  while :; do
    if [ "$CYCLES_RUN" -gt 0 ]; then
      rc=0
      [ $(( $(now_unix) - RUN_START_UNIX )) -ge "$RUN_CAP_S" ] || rc=1
      if [ "$rc" -eq 0 ]; then STOP_REASON="duration_cap"; break; fi
    fi
    LAST_CYCLE="$cycle"
    CYCLES_RUN=$((CYCLES_RUN + 1))
    run_cycle "$cycle"
    case "$CYCLE_RESULT" in
      stop) break ;;
      shipped) CONSECUTIVE_FAILED=0 ;;
      failed) CONSECUTIVE_FAILED=$((CONSECUTIVE_FAILED + 1)) ;;
    esac
    if [ "$CONSECUTIVE_FAILED" -ge "$FAILED_CYCLE_LIMIT" ]; then
      STOP_REASON="three_failed_cycles"
      break
    fi
    cycle=$((cycle + 1))
  done

  append_run_log "$LAST_CYCLE" STOP "$STOP_REASON"
  run_cleanup "$LAST_CYCLE"
  emit_final_json
}

main "$@"
