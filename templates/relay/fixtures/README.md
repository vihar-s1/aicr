# Relay fixtures

Each scenario directory holds `c<n>/<role>.json` files, one per role per cycle (`planner`, `plan_reviewer`, `coder`, `code_reviewer`, `qa`, `committer`, plus `cleanup` in the final cycle). `bin/relay.sh` reads them when `RELAY_MOCK_DIR` points at a scenario: planner returns `planner_done`, reviewers `verdict` (`approve`), coder and committer `status` (`ok`), qa `status` (`pass`), cleanup `mode`, `status` and `backup_branch`. Any role may return `{"error":"fatal_context"}` to stop the run. A missing or non-JSON fixture is a role failure (exit 10). Scenarios: `happy-path` (ships one cycle, planner done in c2), `three-fail` (committer fails three cycles), `fatal-context` (coder fatal, no cleanup).

Cleanup scenarios: `cleanup-aborted` (planner done in c1; cleanup returns `aborted` with `reason` `protected_branch`) and `cleanup-failed` (cleanup in `apply` mode returns `failed` with `reason` `rebase_conflict`). The cleanup fixture may carry an optional `reason` field, a single snake_case token. It is surfaced only when status is `aborted` or `failed`: as `reason=<token>` on the `CLEANUP_END` log line and as `cleanup.reason` in the final JSON.

`cleanup-no-status` (cycle 1 ships, planner done in c2; cleanup JSON has no `.status`) exercises the missing-status guard: `relay.sh` logs `CLEANUP_END <mode> failed reason=missing_status`, prints nothing on stdout and exits 11.

Exit 11: the cleanup role returned JSON without a non-empty string `.status` (`CLEANUP_FAIL missing_status`).

`planner-missing-both` (c1 planner JSON has neither `planner_done` nor a non-empty `.feature`) exercises the planner guard: `relay.sh` logs `ROLE_FAIL planner missing_plan_fields`, prints nothing on stdout and exits 12.

Exit 12: the planner role returned JSON with neither `planner_done:true` nor a non-empty string `.feature` (`PLANNER_FAIL missing_plan_fields`).

`plan-reviewer-missing-verdict` (c1 plan_reviewer JSON is `{}`, no non-empty string `.verdict`) exercises the plan-reviewer guard: `relay.sh` logs `ROLE_FAIL plan_reviewer missing_verdict`, prints nothing on stdout and exits 13.

Exit 13: the plan_reviewer role returned JSON without a non-empty string `.verdict` (`PLAN_REVIEWER_FAIL missing_verdict`).

`code-reviewer-missing-verdict` (c1 code_reviewer JSON is `{}`, no non-empty string `.verdict`) exercises the code-reviewer guard: `relay.sh` logs `ROLE_FAIL code_reviewer missing_verdict`, prints nothing on stdout and exits 14.

Exit 14: the code_reviewer role returned JSON without a non-empty string `.verdict` (`CODE_REVIEWER_FAIL missing_verdict`).

`qa-missing-status` (c1 qa JSON is `{}`, no non-empty string `.status`) exercises the qa guard: `relay.sh` logs `ROLE_FAIL qa missing_status`, prints nothing on stdout and exits 15.

Exit 15: the qa role returned JSON without a non-empty string `.status` (`QA_FAIL missing_status`).

`committer-missing-status` (c1 committer JSON is `{}`, no non-empty string `.status`) exercises the committer guard: `relay.sh` logs `ROLE_FAIL committer missing_status`, prints nothing on stdout and exits 16.

Exit 16: the committer role returned JSON without a non-empty string `.status` (`COMMITTER_FAIL missing_status`).
