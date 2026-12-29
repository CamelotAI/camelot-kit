# elixir-review

A review skill for Elixir, Phoenix, Ecto, LiveView, Oban, Ash and Absinthe code. It has two modes: `pr` (diff → verdict) and `audit` (whole repo → ranked report). It is read-only by default. With `--fix` (e.g. `/elixir-review pr 228 --fix`), `pr` mode fixes confirmed P0/P1 findings and re-reviews its own fixes, for at most `--max-rounds` rounds (default 3). It asks before editing and never commits or pushes unless you ask. It uses the open Agent Skills format (`SKILL.md` + `scripts/` + `references/`), so the same folder works in several agent tools.

Part of CamelotKit. Install it with the repo's top-level `install.sh`.

## Where it lives

`install.sh` (at the CamelotKit root) links the skill into `~/.agents/skills/`, the shared user-level skills directory, and into `~/.claude/skills/` for Claude Code.

| Tool | Reads this skill from | Invoke |
|---|---|---|
| Claude Code | `~/.claude/skills/elixir-review` (symlink) | `/elixir-review pr 228` |
| Codex CLI | `~/.agents/skills` (older versions: `~/.codex/skills`) | "use the elixir-review skill: pr 228", or pick it from the skills list |
| Gemini CLI | `~/.agents/skills` or `~/.gemini/skills` | "use the elixir-review skill: audit" |
| Antigravity (`agy`) | `~/.agents/skills` or `~/.gemini/config/skills` | "use the elixir-review skill: pr origin/main" |
| Kimi Code | `~/.agents/skills` or `~/.kimi-code/skills` (older kimi-cli: `~/.kimi/skills`, `~/.claude/skills`) | `/skill:elixir-review pr 228` |

The plain-language form ("use the elixir-review skill to review PR 228") works everywhere, because every tool matches skills by their `description`.

Check that a tool sees the skill by starting it in an Elixir repo and asking "which skills do you have?".

## What's tool-specific

The skill is written in tool-neutral terms:

- **Model roles** (`fast`, `standard`, `strong`, `strongest`) instead of model names. `SKILL.md` maps them for each tool.
- **Subagents are optional.** Without them, the skill runs specialists one at a time in "sequential mode" and keeps findings in `.review/<dir>/findings-*.md` to save context.
- Scripts are plain bash (macOS bash 3.2 compatible) plus SQL. They need `git`, `mix`, and optionally `gh` and `psql`.

## Layout

```
SKILL.md                    workflow for both modes (entry point)
scripts/quality.sh          tool gate → summary table (--fast for PRs)
scripts/risk-grep.sh        risk flags: --diff BASE | --repo
scripts/inventory.sh        system map for audits
scripts/prod-evidence.sql   read-only Postgres + Oban evidence
references/*.md             one checklist per specialist, report template, CI template
```
