# aicr Specification

**Version:** 0.3
**Updated:** 2026-09-29
**Verified against:** Claude Code 2.1.236

---

## What This Is

A standard for structuring AI assistant configuration in software projects. The
`.ai/` folder works for Claude, Cursor, Copilot, and whatever comes next.
Tool-specific details live inside it; the folder itself is neutral.

Two goals, equally weighted:

1. **Config sharing** — commit it, review it, onboard from it
2. **Token control** — prevent waste: wrong model, bloated context, needless reads

---

## Directory Layout

```
<project_root>/
├── CLAUDE.md -> .ai/CLAUDE.md     # symlink; Claude reads from the root
└── .ai/
    ├── config                     # model tiers, effort, context limits
    ├── CLAUDE.md                  # project context and conventions
    ├── exclusions.md              # what the assistant must never read
    ├── scope.md                   # in-scope / read-only / off-limits
    ├── tools.md                   # tool permissions, output format standards
    ├── token-budget.md            # which tier and effort fits which task
    └── hooks/
        ├── exclude-guard.sh       # enforces exclusions.md
        ├── context-guard.sh       # warns on context budget
        └── tier-context.sh        # injects the routing policy at session start
```

Claude reads `CLAUDE.md` from the project root, so symlink it:

```bash
ln -s .ai/CLAUDE.md CLAUDE.md
```

`./setup.sh --init <dir>` does the whole scaffold, including hook wiring.

---

## 1. `config` — the single source of lookup

The only file holding concrete values. Every other file refers to its keys by
name and never restates a number or a model ID.

```
MODEL_FAST=
MODEL_BALANCED=
MODEL_DEEP=

EFFORT_FAST=low
EFFORT_BALANCED=medium
EFFORT_DEEP=high
EFFORT_DEFAULT=medium

ROUTE_FAST=search,grep,find,lookup,explain,...
ROUTE_BALANCED=fix,implement,add,edit,refactor,...
ROUTE_DEEP=review,architect,audit,security,debug,...

MAX_FILES=25
WARN_FILES=15
MAX_FILE_LINES=400
AGENT_MD_MAX_LINES=150
TURNS_PER_SESSION=40
```

Each tier resolves to a triple — `MODEL_<TIER>`, `EFFORT_<TIER>`, `ROUTE_<TIER>`
— so a consumer needs one lookup, not three. The `ROUTE_*` lists must be
disjoint; `validate.sh` fails a config where a keyword appears in two tiers.

Plain `KEY=value`: shell-sourceable and greppable, so the hooks and
`validate.sh` read it without a parser or a dependency.

**Model tiers are vendor-neutral by design.** `FAST` / `BALANCED` / `DEEP`
describe the work, not the vendor. A project on a different assistant fills in
different IDs; a project switching providers edits three lines. No other file
names a model, so nothing else rots when a provider ships a new version.
`validate.sh` fails a `token-budget.md` that hardcodes a model ID.

---

## 2. Exclusions (`exclusions.md`)

Gitignore-style globs the assistant must not read, reference, or pull into
context. A hard boundary, not a suggestion.

Covers secrets, generated output, lockfiles, binary assets, and internal docs.
Syntax and matching semantics: [docs/hooks.md](docs/hooks.md).

**Enforcement is not optional.** Without `hooks/exclude-guard.sh` wired up, this
file is a comment. See §6.

---

## 3. Token Budget (`token-budget.md`)

Maps work to a tier and an effort level. Highest-leverage file in the spec,
because model choice dominates cost.

| Task | Tier |
|---|---|
| Search, grep, lookup, explaining code | `FAST` |
| Bug fixes, feature work, routine edits | `BALANCED` |
| Architecture, code review, complex debugging | `DEEP` |

Each tier carries its own effort (`EFFORT_FAST`, `EFFORT_BALANCED`,
`EFFORT_DEEP`), with `EFFORT_DEFAULT` for work matching no tier.

Escalate only when getting it right the first time saves 3+ follow-up turns.

**The routing policy is machine-readable.** `ROUTE_*` exists so the mapping is
consumed, not just read: `tier-context.sh` injects it at session start, and an
external orchestrator can resolve a tier without re-deriving the policy. One
declaration, several consumers — which is the whole reason `.ai/` is a shared
convention rather than a private notes file.

The file also carries context strategy and compaction triggers. Numeric limits
come from `config`, never from this file.

---

## 4. Tool Permissions (`tools.md`)

An allow/deny table for tool use, a denied-command list that holds even when
`bash` is allowed, the project's standardized tooling, and output format
standards per task type (bug fixes, refactors, new features, code review).

Output format standards belong here rather than in `CLAUDE.md`: they are
behavioral constraints, and `CLAUDE.md` pays for its length every turn.

---

## 5. Scope (`scope.md`)

Three tiers, in descending permission:

- **In-Scope** — read and modify freely
- **Out-of-Scope** — read-only; modify only on explicit instruction
- **Off-Limits** — never read or modify

`scope.md` is advisory to the assistant. `exclusions.md` is the enforced layer;
anything that must not be read belongs there too.

---

## 6. Enforcement (`hooks/`)

| Hook | Event | Effect |
|---|---|---|
| `exclude-guard.sh` | `PreToolUse` on `Read\|Edit\|Write` | Blocks paths matching `exclusions.md` (exit 2) |
| `context-guard.sh` | `PostToolUse` on `Read` | Warns at `WARN_FILES`, then `MAX_FILES` |
| `tier-context.sh` | `SessionStart` | Returns the routing policy as `additionalContext` |

The contract, the wiring JSON, the `jq` dependency, and how to test a hook:
[docs/hooks.md](docs/hooks.md).

Three things most published versions of this hook get wrong — stated here
because they make the difference between working and silently doing nothing:
input arrives as **JSON on stdin** (there is no `CLAUDE_TOOL_INPUT`
environment variable); **exit 2 blocks** while exit 1 lets the call through;
and a `while read` loop **in a pipeline** runs in a subshell, so exiting from
inside it never reaches the hook's exit status.

---

## 7. Assistant Settings

For Claude Code, verified against 2.1.236:

```json
{
  "model": "sonnet",
  "effortLevel": "medium",
  "autoCompactEnabled": true,
  "env": { "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE": "65" }
}
```

`config` is what humans and the validator read; `settings.json` is what the
tool reads. Keep them in sync with `.ai/bin/sync-settings.sh`, which resolves
the BALANCED tier (`MODEL_BALANCED`, `EFFORT_DEFAULT`) and merges `model` +
`effortLevel` into `.claude/settings.json` without touching other keys.
`--check` returns non-zero if they have drifted — run it in CI.

`ignorePatterns` and `autoCompactThreshold` are **not** settings keys, despite
circulating widely. Use the hook in §6 to exclude files.

---

## 8. `CLAUDE.md`

Read at the start of every session and prepended every turn, which makes it the
most expensive repeated cost in the project.

Required sections: **What This Is**, **Architecture**, **Development Commands**,
**Conventions**, **What NOT To Do**, **Current Focus**.

Hard limit: `AGENT_MD_MAX_LINES` (default 150), enforced by `validate.sh`.

Writing rules and the rationale: [docs/templates.md](docs/templates.md).

**What goes where:** `CLAUDE.md` is for understanding the project. Everything
else in `.ai/` is a behavioral constraint. Mixing them bloats the one file that
gets re-read every turn.

**Anti-patterns that cause CLAUDE.md to grow past the limit** — each belongs
elsewhere:

| Pattern | Where it belongs |
|---|---|
| Tool usage examples, command recipes beyond 3 lines | `tools.md` or `docs/` |
| Skill inventories, one-line-per-skill summaries | a separate index file, referenced |
| Historical decision records / ADR-style context | `docs/` or git log |
| Per-contributor or team conventions | team docs, not assistant context |
| Setup / install instructions beyond 1–2 lines | `README.md` |
| Workflow recipes ("to deploy, run X then Y then Z") | `docs/` |
| Important-sounding callouts repeated across sections | pick one home, link from the others |

The validator flags every single H2 section over 40 lines even when the file
total is still under the limit — a bloated section squeezes the required ones
and is the usual shape of growth before the hard cap fires.

---

## Validation

`./validate.sh [dir]` — zero dependencies, exit 0 on pass. Checks structure,
`config` keys and their internal consistency, routing-keyword disjointness,
required sections, hook installation and wiring, `CLAUDE.md` length (total
and per-H2-section), and `.gitignore` coverage for secrets.

**Wire it as a gate.** The validator is advisory until something runs it on
every change. Two recommended integrations:

- **Pre-commit hook.** `docs/hooks.md` shows the three-line `.git/hooks/pre-commit`
  that refuses a commit when the validator fails.
- **CI.** For GitHub Actions, one job suffices:

  ```yaml
  - uses: actions/checkout@v4
  - run: ./validate.sh .
  ```

  This catches CLAUDE.md growth and config drift at PR time, which is the
  only moment where enforcement is cheap.

`./validate.sh --check [dir]` verifies the emitted `.cursorrules` and
`.github/copilot-instructions.md` are in sync with `.ai/` (exit 0 in sync).

`./validate.sh --measure [dir]` reports what the always-loaded files cost per
turn and per session. `CLAUDE.md` is re-sent every turn, so it is the only file
whose size compounds — this is what makes the 150-line limit a measurement
rather than a guess. Counts are estimated at ~3.7 chars/token; for an exact
figure use the Anthropic API's `count_tokens` endpoint (not `tiktoken`, which
is OpenAI's tokenizer and will not match).

This repo passes its own validator. That is a requirement, not a nicety.

---

## What This Is NOT

A CLI, a registry, a package, or a config format. Two shell scripts and a
folder of markdown. Read the spec once, set up `.ai/`, commit it, and never
think about this repo again — except when onboarding someone new.

---

## Relay

`RELAY_<ROLE>` keys in `config` bind each relay role (ORCHESTRATOR, PLANNER,
PLAN_REVIEWER, CODER, CODE_REVIEWER, QA, COMMITTER) to a tier: `FAST`,
`BALANCED`, `DEEP`, or `AUTO`. Tiers resolve through `MODEL_<TIER>` and
`EFFORT_<TIER>`, so no model names appear in the bindings.

`AUTO` means "resolve per slice via the `ROUTE_*` keyword matching". Only the
planner defaults to it, because it alone sees the slice description; every
other role has a fixed workload per cycle.

The lite profile is a sparse overlay. Each `RELAY_LITE_<ROLE>` is optional and
falls back per key: `RELAY_LITE_<ROLE>` → `RELAY_<ROLE>` → `BALANCED`.

`validate.sh` contract: skip entirely if no `RELAY_*` key exists; fail on a
value outside the four above, an unknown role suffix, or a partial standard
profile (some but not all seven keys); warn, never fail, when a bound tier's
`MODEL_<TIER>` is empty.

The resolver and orchestrator ship as templates:
`templates/bin/route-tier.sh` resolves a role to a tier and model, and
`templates/relay/agents/orchestrator.md` drives the loop.

### Resolver contract (`route-tier.sh --role` / `--profile`)

`--role <NAME>` takes a role name. Matching is case-insensitive, but
underscores are required: the uppercased input must match one of
`ORCHESTRATOR`, `PLANNER`, `PLAN_REVIEWER`, `CODER`, `CODE_REVIEWER`, `QA`,
`COMMITTER`. Hyphens exit 5 (`plan-reviewer` uppercases to `PLAN-REVIEWER`,
which is not in the list). `--profile <standard|lite>` defaults to `standard`;
any other value exits 6.

Resolution order with `--role <ROLE>`:

- profile=lite: `RELAY_LITE_<ROLE>` if set (even to `AUTO`), else
  `RELAY_<ROLE>` if set, else `BALANCED`.
- profile=standard: `RELAY_<ROLE>` if set, else `BALANCED`.
- An `AUTO` result falls through to keyword routing
  (`ROUTE_DEEP` > `ROUTE_BALANCED` > `ROUTE_FAST`) using the trailing
  slice-text args.

A non-`AUTO` role binding ignores the slice-text args entirely, and `--strict`
never exits 4 for a fixed binding.

Output flags: `--model` prints the resolved model, `--tier` prints the
resolved tier (never the literal `AUTO`), `--effort` prints the effort. The
default output is `TIER MODEL EFFORT`.

Exit codes:

- `0` — resolved
- `2` — `--role` or `--profile` given without a value (next arg missing or
  starts with `--`)
- `3` — config file not found
- `4` — `--strict` and no keyword matched (`AUTO` path only)
- `5` — unknown role name
- `6` — unknown profile value
- `7` — resolved `RELAY_*` / `RELAY_LITE_*` value not in
  `{FAST,BALANCED,DEEP,AUTO}`

Without `--role`, `--profile` is still validated (`--profile bogus` exits 6)
but has no other effect; the default keyword routing path runs.

### Installation (`setup.sh --relay`)

`./setup.sh --relay <project>` installs the relay globally and scaffolds the
project's planning docs.

- It installs the orchestrator agent and the 6 role skills into
  `~/.claude/agents/relay-orchestrator.md` and `~/.claude/skills/role-*/SKILL.md`,
  and scaffolds `<project>/.ai/relay/project.md` and
  `<project>/.ai/relay/tracker.md` from the templates.
- The orchestrator frontmatter's `model:` is resolved from the target
  project's `.ai/config` via `route-tier.sh --role orchestrator --model`, so
  each project's relay uses that project's model tier bindings.
- Global install is intentional: one orchestrator serves every aicr-shaped
  project. Planning docs are per-project and live under `.ai/relay/` alongside
  `.ai/hooks/` and `.ai/bin/`, not under `.claude/`. On re-runs each global
  file is byte-compared with `cmp`: identical files are left alone, and any
  change writes a timestamped `<path>.bak.<ts>` backup before the new content
  lands. Project scaffold files (project.md, tracker.md) are only created when
  absent, never overwritten.

### Driver selection

The `<driver>` key in `project.md` picks `llm` (default) or `script`. This is Phase-b wiring. Existing installs that lack the key default to `llm`, so no action is needed. `script` delegates the run to `.ai/relay/bin/relay.sh` and is experimental and mock-only pending Phase c1.

**Phase c1 — real LLM dispatch in relay.sh.** relay.sh currently exits 7 when `RELAY_MOCK_DIR` is unset. The planned hook point is an `llm_dispatch` shell function invoked per role: it subprocesses the configured model runner, passes the role skill and inputs, and parses the JSON return. **Acceptance:** one green end-to-end relay run against aicr itself using `<driver>=script`. `<driver>=llm` remains the installer default; c1 does NOT flip the default.

**Phase c2 — flip the installer default.** Change the `<driver>` default in `templates/relay/project.md.template` from `llm` to `script`, and update the orchestrator.md Lifecycle block to reflect the flip. **Acceptance:** gated on c1 green AND one additional green e2e run against a second project (not aicr). Existing installs keep their explicit `<driver>` value; an absent key resolves to the then-current default.

The script driver validates `--hours` on entry: it must match `^[0-9]+(\.[0-9]+)?$` AND fall in `(0, 168]` (one week). The driver exits 2 on violation with message `--hours must be a positive number <= 168 (e.g. 1 or 1.5): <v>`. Same validation applies to `RELAY_FAKE_NOW` when provided.

relay.sh exit codes (mirrors the header in `templates/relay/bin/relay.sh`):

| Code | Meaning |
|------|---------|
| 0 | run finished |
| 2 | usage error / project.md unreadable / required placeholder missing |
| 3 | jq not installed |
| 7 | Phase (a) mock-only: no `RELAY_MOCK_DIR` set |
| 9 | invalid role name |
| 10 | fixture missing or not valid JSON (role failure) |
| 11 | cleanup role JSON lacks `.status` (CLEANUP_FAIL missing_status) |
| 12 | planner role JSON lacks `planner_done:true` AND non-empty `.feature` (PLANNER_FAIL missing_plan_fields) |
| 13 | plan_reviewer role JSON lacks `.verdict` (PLAN_REVIEWER_FAIL missing_verdict) |
| 14 | code_reviewer role JSON lacks `.verdict` (CODE_REVIEWER_FAIL missing_verdict) |
| 15 | qa role JSON lacks `.status` (QA_FAIL missing_status) |
| 16 | committer role JSON lacks `.status` (COMMITTER_FAIL missing_status) |

Note: route-tier.sh also uses exit 7 for an unrelated error; relay.sh never calls route-tier.sh yet, so the overlap is scoped to Phase (a).

### Activating the lite profile

The orchestrator reads `AICR_RELAY_PROFILE` from its launch prompt, not from an
exported environment variable: the launcher embeds the value in the prompt
text. When it is unset, the profile is `standard`. To opt into lite, the
launcher (e.g. `/relay lite`) passes `AICR_RELAY_PROFILE=lite` in the launch
prompt, and the orchestrator forwards that value to every
`route-tier.sh --profile` call. aicr ships one orchestrator
(`templates/relay/agents/orchestrator.md`); the lite profile is a config
overlay (`RELAY_LITE_*`), not a second agent.

### Post-run cleanup

After a run stops, a dedicated role, `role-relay-cleanup`, tidies the commit
history the run produced. The orchestrator dispatches it once per run, after
the final-suite verification and cost report and before `SubagentHandback`,
unless the stop reason is `fatal_context`. It has a 10-minute budget. The
contract lives in `templates/relay/agents/orchestrator.md` § `Post-cleanup pass`
and `templates/relay/skills/role-relay-cleanup/SKILL.md`; this section does not
restate it.

**Config.** The project sets `<cleanup_mode>` in `project.md` under
`## Post-run cleanup`. Values: `off`, `dry-run`, `apply`. When the key is
absent the mode is `dry-run`.

- **`off`** — the orchestrator logs `CLEANUP skipped mode=off` and does not
  dispatch the role.
- **`dry-run`** (default) — the role proposes a squash plan that groups the
  run's cycle commits by affinity (feat+test, fix+follow-up, revert+reland).
  It writes the plan to `tracker.md` under `## Cleanup — <run_id>` and
  summarises it in `run.log`. It makes no git mutation.
- **`apply`** — the role creates a safety branch `relay-backup-<run_id>` at the
  pre-cleanup HEAD, then rewrites history on the working branch. It refuses to
  run on `main`, `master` or `trunk`, and it refuses to touch any commit that
  is already pushed. The final JSON `cleanup` field reports `status`,
  `backup_branch`, `commits_before` and `commits_after`.

**Installer wiring.** `setup.sh --relay` ships
`~/.claude/skills/role-relay-cleanup/SKILL.md` alongside the other six role
skills. `RELAY_ROLES` holds the bare name `relay-cleanup`.

**Flipping to apply.** Review several dry-run plans first. When they look
right, set `<cleanup_mode>` to `apply` in `project.md`.

---

## Roadmap

**Phase 2 — cross-assistant generators (shipped).** `.ai/bin/emit-cursor.sh` and
`.ai/bin/emit-copilot.sh` are explicit, scripted one-shots: read `.ai/CLAUDE.md`
plus `.ai/tools.md` and write `.cursorrules` and `.github/copilot-instructions.md`
at the project root. Scripts, not daemons — the author re-runs them after
editing `.ai/`, same as `sync-settings.sh`. `validate.sh --check` (shipped) verifies the
generated files are current. `.ai/` stays the single source of truth; the
emitted files are build artifacts and should be gitignored or regenerated in
CI, not hand-edited.

Per-target memory filenames and hook/skill support for `--target`: see `docs/targets.md`.

**NB4a — compression stacking selector (shipped).** `setup.sh --tools --compression {rtk|headroom|both|none}` chooses which compression layers install; default `both` preserves prior behavior, `--no-headroom` is a deprecated alias for `rtk`. Stacking trade-offs are in `docs/token-optimization.md#stacking`. Runtime coordination, savings measurement and a validator check for stacked config are follow-ups.
