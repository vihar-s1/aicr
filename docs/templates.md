# Templates

`templates/` is the deliverable. Copy it into a project as `.ai/` and fill it in:

```bash
cp -r templates/ your-project/.ai/
mv your-project/.ai/CLAUDE.md.template your-project/.ai/CLAUDE.md
ln -s .ai/CLAUDE.md your-project/CLAUDE.md
```

The symlink exists because Claude reads `CLAUDE.md` from the project root, while
`.ai/` is the source of truth for everything else.

## What each file is for

| File | Role | Read by |
|---|---|---|
| `config` | Model tiers, effort, routing policy, context limits | hooks, `validate.sh`, orchestrators, humans |
| `CLAUDE.md` | Project context and conventions | the assistant, every turn |
| `exclusions.md` | Paths the assistant must never read | `exclude-guard.sh` |
| `scope.md` | In-scope / read-only / off-limits directories | the assistant |
| `tools.md` | Tool permissions and output format standards | the assistant |
| `token-budget.md` | Which tier and effort level fits which task | the assistant |
| `hooks/` | Enforcement scripts — see [hooks.md](hooks.md) | Claude Code |

## config is the single source of lookup

`config` is the only file that holds concrete values. The markdown files refer
to its keys by name and never restate a number or a model ID. Change a limit in
one place and the hooks, the validator, and the guidance all follow.

Each tier resolves to a triple — `MODEL_<TIER>`, `EFFORT_<TIER>`, `ROUTE_<TIER>`
— so one lookup answers "which model, how hard should it think, and what work
belongs here". The `ROUTE_*` lists make the policy machine-readable, which is
what lets `tier-context.sh` inject it and an external orchestrator consume it
without re-deriving it.

Model tiers are deliberately vendor-neutral — `MODEL_FAST`, `MODEL_BALANCED`,
`MODEL_DEEP`. A project using Cursor or Copilot fills in different IDs; a
project that switches providers edits three lines. Nothing else mentions a
model by name, so nothing else rots when a provider ships a new version.

## Filling in CLAUDE.md

Every byte is prepended to every turn, which makes it the most expensive
repeated cost in the project. Rules that matter:

1. **Hard limit: `AGENT_MD_MAX_LINES` (default 150).** `validate.sh` enforces
   it — total and per-H2-section (40-line cap per section).
2. **Commands over descriptions.** `` `pnpm test` `` beats "we use vitest."
3. **Explicit over implicit.** "Never use `npm install`" beats "we prefer pnpm."
4. **Bullets, not paragraphs.**
5. **Keep `Current Focus` fresh.** A stale focus section points the assistant at
   the wrong work.
6. **Audit quarterly.** Cut anything the assistant hasn't needed in a month.

Required sections are listed in [../SPEC.md](../SPEC.md) and checked by
`validate.sh`.

Run `validate.sh --measure` to see what it actually costs. The limit exists
because this file is re-sent every turn; the measurement turns that from a
rule of thumb into a number.

### What NOT to put in CLAUDE.md

Real projects grow their `CLAUDE.md` into 100 KB+ monsters by inlining the
wrong things. Each of these belongs elsewhere:

- **Tool recipes, usage examples, command cookbooks.** Three-line recipes
  compound. Put them in `tools.md` or `docs/`.
- **Skill inventories.** A one-liner per skill times a few dozen skills is a
  full CLAUDE.md on its own. Maintain a separate index and reference it.
- **Historical decisions and context.** Why we chose X over Y last year is
  git log or `docs/adr/`, not every-turn context.
- **Per-contributor or team conventions.** Code review etiquette, Slack
  norms, PR process — these are team docs, not assistant instructions.
- **Setup / install instructions beyond 1–2 lines.** `README.md`.
- **Multi-step workflow recipes.** "To deploy, do A then B then C" → `docs/`.
- **Important-sounding callouts repeated across sections.** Pick one home
  and link from the others.

If the answer to "should this be in CLAUDE.md" is "it's important" — that's
not the question. The question is "does the assistant need this every turn,
or can it look it up when relevant?" If the latter, it belongs elsewhere.

### Enforcement — make the limit real

The validator is advisory until something runs it on every change. Two
recommended integrations:

- **Pre-commit hook.** See [hooks.md § Validator pre-commit hook](hooks.md).
- **CI.** One job in GitHub Actions:

  ```yaml
  - uses: actions/checkout@v4
  - run: ./validate.sh .
  ```

Wire one or both. A limit nobody runs is a limit that will be blown past.

## What belongs where

CLAUDE.md is for understanding the project. The other `.ai/` files are
behavioral constraints. Keep them separate — mixing them bloats the file that
gets re-read every turn.

## bin/route-tier.sh — the reference resolver

`config` declares the routing policy; `bin/route-tier.sh` is the one
implementation of reading it, so consumers route identically instead of each
reimplementing the match.

```
route-tier.sh "migrate the dashboard to React"   # DEEP opus high
route-tier.sh --model "fix the P&L rounding"     # sonnet
route-tier.sh --strict --tier "frobnicate"       # exit 4, no output
```

Matching is case-insensitive and word-bounded, so `add` does not fire inside
`address`. Precedence is DEEP > BALANCED > FAST: a task naming work from two
tiers gets the more capable one, because under-spending on a hard task is paid
back with interest in rework.

Exit codes carry the part callers get wrong. `0` resolved, `3` no config, and
with `--strict`, `4` nothing matched. A caller that cannot tolerate a guess
uses `--strict` and keeps its own default on `3` or `4` — "I could not classify
this" must not reach the dispatcher disguised as `DEFAULT_TIER`.

`bin/emit-cursor.sh` generates `.cursorrules` for Cursor from `.ai/CLAUDE.md`
followed by `.ai/tools.md`, so `.ai/` stays the single source of truth and the
output is never hand-edited (it is gitignored). `--check` exits 1 when
`.cursorrules` is missing or has drifted, and prints the diff on stderr; a
missing input file exits 2.

`bin/emit-copilot.sh` does the same for GitHub Copilot, writing
`.github/copilot-instructions.md` (creating `.github/` if needed) from the same
two inputs. The output is gitignored, `--check` behaves identically, and the
exit codes match `emit-cursor.sh`. Both emitters share the scaffolding in
`bin/emit-common.sh`, which they source.

## Config merge helpers

Two helpers let an installer change a user's existing config without clobbering
it. Both are idempotent, never delete existing content, and take `--check`
(exit 1 when a change is pending, no write) so they work in dry runs.

`bin/jq-merge.sh --target <file> [--source <file>]` deep-merges a JSON object
(from `--source`, or stdin) into the target. Objects merge recursively; arrays
are replaced, not concatenated, so the source list wins. A missing target is
created as `{}`. Output is `jq .` formatted, so a second run changes nothing.
Both top levels must be objects (exit 4 otherwise); exit 3 means jq is absent.

`bin/append-toml.sh --target <file> [--section <name>] [--key <k> --value <v>]`
ensures a `[name]` header and/or a `k = v` line exists. It matches the header
line exactly (`[a.b]` is not `[a]`) and a key only when the line starts with
`k =` (`model` is not `model_fast`). The value is written verbatim, so quote
strings yourself. Exit 4 means neither a section nor a key was given.

Non-goals: neither script removes or edits existing entries, parses full TOML
(comments, inline tables and multi-line values are left alone), or merges
non-JSON formats. Run either with `--help` for flags and exit codes.
