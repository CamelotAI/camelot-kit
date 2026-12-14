# elixir-architecture

An architecture investigation skill for Elixir projects (Phoenix, Ash, Ecto, Oban, LiveView, Absinthe).
It produces one Markdown report with Mermaid diagrams:

1. Frameworks and architecture-level Elixir dependencies
2. Outside dependencies: databases, caches, cron and schedulers, external APIs, OS binaries, deploy
   targets
3. ER diagram of the data model (Ash and Ecto, one per store and domain)
4. Components, interactions and data flows (system context, domain dependencies, key sequences)
5. Tables of Ash resources and Ecto schemas: fields, types, keys, relationships
6. Table of Oban jobs: workers, cron, AshOban triggers, queues, what enqueues what
7. Frontend, for UI apps, via the `frontend-architecture` skill: JS stack, LiveView hooks and
   event contracts, client async work
8. A summary with a ranked roadmap

Every section ends with strengths, weaknesses (with impact) and recommendations (with effort).

Part of CamelotKit. Install it with the repo's top-level `install.sh`.

## Invoke

| Tool | Example |
|---|---|
| Claude Code | `/elixir-architecture` or `/elixir-architecture --depth deep` |
| Kimi Code | `/skill:elixir-architecture` |
| Codex, Gemini CLI, Antigravity | "use the elixir-architecture skill on this repo" |
| Camelot task | Put the same sentence in the task description |

The output goes to `.review/<date>-architecture/architecture-report.md`, next to the raw script
outputs. `.review/` is added to `.git/info/exclude`.

## How it works

Three scripts collect facts, and the agent reads the code to judge them:

- `scripts/stack.sh`: grep only, so it runs on any checkout. It covers deps by role, repos,
  compose/Docker/deploy services, env vars, outbound hosts, `System.cmd`/ports, schedulers and PubSub.
- `scripts/introspect.exs`: run with `mix run --no-start`. It loads the compiled modules (without
  starting the app or a DB) and reads Ash resource info, Ecto `__schema__`, Oban worker options,
  the Oban config and crontab, AshOban triggers and Phoenix routes. Writes Markdown tables and
  Mermaid `erDiagram` files.
- `scripts/flows.sh`: `mix xref graph` grouped by context. It gives fan-in/out, edges between
  groups, a raw flowchart, compile-time cycles, the supervision tree and layering shortcuts.

If the project doesn't compile on the machine (for example, a missing Elixir version), the skill
falls back to reading resources, schemas, migrations and workers directly, and says so in the report.

Scripts are plain bash (macOS bash 3.2 compatible) plus one `.exs`. They need `git` and `mix`.

## Layout

```
SKILL.md                     workflow (entry point)
scripts/stack.sh             frameworks and outside services (no compile)
scripts/introspect.exs       schemas, ER diagrams, jobs, routes (compiled modules)
scripts/flows.sh             context dependency graph from xref
references/assessment.md     strengths / weaknesses / recommendations format
references/frameworks.md     sections 1–2 checklist
references/data-model.md     sections 3 and 5 checklist
references/interactions.md   section 4 checklist and diagrams
references/jobs.md           section 6 checklist
references/report-template.md  report layout and Mermaid tips
```
