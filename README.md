# CamelotKit

Open-source tools and addons for [🏰 Camelot AI](https://camelotai.tech), the open-source agent harness that runs Claude Code, Codex, Kimi Code and Antigravity on your GitHub issues, in the background and not on your laptop. No code is written until you approve the plan.

The addons also work without Camelot AI, in any agent CLI that supports [Agent Skills](https://agentskills.io): Claude Code, Codex, Gemini CLI, Antigravity, Kimi Code.

## What's inside

| Kind | Folder | What it is | How it reaches an agent |
|---|---|---|---|
| **Skills** | [`skills/`](skills/) | Agent Skills: a `SKILL.md`, plus scripts and references | The agent CLI discovers them in `~/.agents/skills`, `~/.claude/skills`, or the project's `.agents/skills` |
| **Rules** | [`rules/`](rules/) | Rule packs for a project's `.camelot/rules/` | A Camelot prompt template mentions them with `@.camelot/rules/<file>.md` |
| **Prompts** | [`prompts/`](prompts/) | Stage prompt templates for Camelot (`planning`, `execution`, `pr_review`, custom) | Pasted into **/prompts** in the Camelot UI |

### Skills

| Skill | Purpose |
|---|---|
| [`elixir-review`](skills/elixir-review/) | Review Elixir, Phoenix, Ecto, LiveView, Oban, Ash and Absinthe code. `pr` mode returns a verdict for a diff. `audit` mode returns a ranked report for a whole repo. Ranks findings by money loss, then security, performance, DB locking, maintainability and docs. Also checks AI tool config and cost. With `--fix`, `pr` mode fixes confirmed P0/P1 findings in a bounded fix-and-re-review loop. |
| [`elixir-architecture`](skills/elixir-architecture/) | Map and assess an Elixir project's architecture: frameworks, outside services and cron, Mermaid ER and data-flow diagrams, Ash/Ecto schema tables, Oban jobs table. Each section ends with strengths, weaknesses and recommendations. |
| [`frontend-architecture`](skills/frontend-architecture/) | Map and assess the JS side of a web app (Phoenix LiveView and colocated hooks, Hotwire, htmx, Inertia, React/Vue/Svelte, Next/Nuxt): stack and bundle, outside scripts, client data model, module graph, client↔server event and API contracts, timers and sockets. Used by `elixir-architecture` for UI apps. |

## Install

```bash
git clone https://github.com/CamelotAI/camelot-kit.git
cd camelot-kit

./install.sh                       # link every skill for your user (~/.agents/skills + ~/.claude/skills)
./install.sh elixir-review         # just one skill
./install.sh --check               # show where each skill is visible
./install.sh --project ~/code/app  # copy skills into a project (.agents/skills + .claude/skills)
```

Use `--project` for Camelot. Camelot clones your repository into a runner container, so a skill has to be **committed to the project** before the agent there can see it. Your home directory isn't in the container. Commit the copied `.agents/skills/` and `.claude/skills/` folders.

## Invoking a skill

| Tool | Example |
|---|---|
| Claude Code | `/elixir-review pr 228` |
| Kimi Code | `/skill:elixir-review pr 228` |
| Codex, Gemini CLI, Antigravity | "use the elixir-review skill to review PR 228" |
| Camelot task | Put the same sentence in the task description, or in a stage prompt template |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Each addon is self-contained in its own folder, works in more than one agent tool, and never needs secrets in the repo.

## License

[MIT](LICENSE)
