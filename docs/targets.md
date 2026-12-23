# Assistant targets

`setup.sh --target <claude|codex|qwen|dsh>` picks which memory filename is
symlinked to `.ai/CLAUDE.md` in a target project. This doc records, per
assistant, what aicr does and does not wire. Update it whenever a `--target`
arm in `setup.sh` changes or an assistant's upstream conventions change.

Note: codex and dsh both resolve to `AGENTS.md`. The collision is intentional;
the two `setup.sh` arms are kept separate so each can diverge independently.

## claude

- **Memory filename:** CLAUDE.md — the filename setup.sh symlinks to .ai/CLAUDE.md
- **Hook model:** PreToolUse/PostToolUse via .claude/settings.json (wired by aicr)
- **Preset skills:** not installed by aicr
- **Source:** https://docs.claude.com/en/docs/claude-code/memory

## codex

- **Memory filename:** AGENTS.md — the filename setup.sh symlinks to .ai/CLAUDE.md
- **Hook model:** not wired by aicr; hooks inert
- **Preset skills:** not installed by aicr
- **Source:** inferred, no primary source fetched; AGENTS.md is the widely documented Codex convention

## qwen

- **Memory filename:** QWEN.md — the filename setup.sh symlinks to .ai/CLAUDE.md
- **Hook model:** not wired by aicr; hooks inert
- **Preset skills:** not installed by aicr
- **Source:** inferred, no primary source fetched; QWEN.md is the Qwen Code context-file convention

## dsh

Factory Droid. Earlier aicr versions used `DSH.md`, a guess; the Factory docs
do not mention it. Droid also supports hooks (`.factory/hooks.json`) and
built-in skills, but aicr wires none of them.

- **Memory filename:** AGENTS.md — the filename setup.sh symlinks to .ai/CLAUDE.md
- **Hook model:** not wired by aicr; hooks inert
- **Preset skills:** not installed by aicr
- **Source:** https://docs.factory.com/cli/configuration/agents-md ("Use AGENTS.md for new guidance"; CLAUDE.md also read)

## Idempotency

The symlink step is user-wins: setup.sh never overwrites a live file or
symlink, even one pointing elsewhere. Only a dangling symlink is backed up
(as `<name>.bak.<timestamp>`) and recreated. Backups land in the project root;
consider a `.gitignore` entry for `*.bak.*`. aicr does not edit `.gitignore`.
