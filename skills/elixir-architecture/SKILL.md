---
name: elixir-architecture
description: Investigate the architecture of an Elixir project (Phoenix, Ash, Ecto, Oban, LiveView, Absinthe). Maps frameworks and architecture-level deps, outside services (DBs, caches, cron, external APIs), draws the DB schema and the component/data-flow diagrams in Mermaid, tabulates Ecto/Ash schemas and Oban jobs, covers the JS frontend of UI apps (with the frontend-architecture skill), and writes a report with strengths, weaknesses and recommendations for each part. Use when asked to explain, document, map, diagram or assess the architecture of an Elixir codebase, or to onboard onto one.
compatibility: Needs bash, git and mix. Compiling the project gives exact schemas, jobs and call graphs; without it the skill falls back to reading the code. Works in any Agent Skills harness (Claude Code, Codex, Gemini CLI, Antigravity, Kimi Code).
---

# Elixir architecture

Maps an Elixir system and judges it. Part of [CamelotKit](../../README.md).

Invocation: `elixir-architecture [path] [--depth quick|standard|deep] [--out DIR]`. How you invoke a skill
differs by tool; see `README.md`.

- `quick`: scripts plus the report, with only the key flow traced. About 20 minutes.
- `standard` (default): every section, with 1–3 traced flows and the cited code read.
- `deep`: also reads every resource, worker and client module, and runs the specialist subagents below.

`<skill-dir>` means the directory that contains this `SKILL.md`. Skill files:

| Path | Use |
|---|---|
| `scripts/stack.sh` | Deps by role, repos, compose/deploy services, env vars, outbound hosts, OS processes, schedulers, PubSub. Grep only, no compile |
| `scripts/introspect.exs` | Loads compiled modules: Ash resources, Ecto schemas → `schemas.md` + Mermaid `er-*.mmd`; Oban config, workers, cron, AshOban → `jobs.md`; Phoenix routes → `routes.md` |
| `scripts/flows.sh` | `mix xref` graph grouped by context: fan-in/out, edges, flowchart, compile cycles, supervision tree, layering shortcuts |
| `references/assessment.md` | Strengths / Weaknesses / Recommendations format, impact and effort scales |
| `references/frameworks.md` | Sections 1–2: what to list and what to look for in deps and outside services |
| `references/data-model.md` | Sections 3 and 5: ER diagrams, schema tables, data model checks |
| `references/interactions.md` | Section 4: which diagrams to draw, boundary and coupling checks |
| `references/jobs.md` | Section 6: jobs table, loop questions, Oban checks |
| `references/report-template.md` | Report layout (section 8) and Mermaid syntax tips |

## Ground rules

1. **Read-only.** Don't edit project code, migrations or config. Don't push, and don't post anywhere.
   The scripts compile the project, which writes `_build/`; that's the only change outside the
   workspace.
2. **Ask before** `mix deps.get` (if deps are missing), before any network call (`mix hex.outdated`),
   and before touching any database. Never connect to production. A read-only replica is used only
   if the user provides it.
3. **Evidence.** Every strength and weakness names a `path:line`, a config key or a script output.
   Mark inferences as inferred.
4. **Workspace:** write everything to `.review/<YYYY-MM-DD>-architecture/` in the repo root (or
   `--out`). Add `.review/` to `.git/info/exclude`. Never commit it.
5. **Asking the user:** use your tool's question UI if it has one. Otherwise ask in chat and wait.

## Step 1: Collect

Run these from the project root (or the umbrella root), writing into the workspace `$OUT`:

```bash
bash <skill-dir>/scripts/stack.sh > "$OUT/stack.md"
mix run --no-start <skill-dir>/scripts/introspect.exs "$OUT"    # schemas.md, er-*.mmd, jobs.md, routes.md
bash <skill-dir>/scripts/flows.sh > "$OUT/flows.md"            # add --depth 3 for big contexts
```

- `introspect.exs` doesn't start the app, so no DB or service needs to be up. It needs the project
  to compile in the current env. If it fails because of the Elixir/OTP version, look for the version
  pinned in `.tool-versions` / `mise.toml` and say which one is needed. Don't install toolchains
  without asking.
- **If compilation isn't possible,** do sections 3, 5 and 6 by reading the code:
  `attributes`/`relationships` blocks, `schema` blocks, migrations, `use Oban.Worker` modules, the Oban
  config and `oban do` blocks. Use `stack.sh` alone for the rest, and note it in the report's
  *Inputs* line.
- **UI apps:** if the project has JS (`assets/`, a `package.json`, colocated hooks), the frontend
  gets its own section. If the `frontend-architecture` skill is installed (usually a sibling of
  this skill's folder), follow its Step 1 with `$OUT` as the output folder:
  `node <frontend-skill-dir>/scripts/inspect.mjs "$OUT/frontend"`. Otherwise use the *Non-Elixir
  code* section of `stack.md` and read `assets/` by hand.
- Also read: `mix.exs`, `config/config.exs`, `config/runtime.exs`, `application.ex`, the router, and
  `README`/`AGENTS.md`/`CLAUDE.md`, for the stated intent and conventions.

## Step 2: Understand

Read the script outputs. Then, in this order:

1. **Frameworks and services** (`references/frameworks.md`): fill the role table and the service
   table. Open each HTTP client module to name what the API is for.
2. **Data model** (`references/data-model.md`): check the ER files and pick the diagrams. Read the
   resources or schemas behind every finding, plus a sample of migrations.
3. **Interactions** (`references/interactions.md`): classify routes, read `flows.md`, and trace the
   1–3 key flows end to end (route or worker → domain → store → PubSub → UI).
4. **Jobs** (`references/jobs.md`): fill the jobs table, confirm each "Triggered by" in the code, and
   answer the loop questions for every recurring job.
5. **Frontend** (UI apps only): follow `frontend-architecture` Steps 2–3 at the chosen depth. In the
   report, keep its executive summary, the stack table, the client↔server contract problems (LiveView
   events with no handler or listener), the async work with no cleanup, and its recommendations. The
   full frontend report goes next to this one as `frontend-report.md`.

For each section, write Strengths, Weaknesses and Recommendations per `references/assessment.md`
while the evidence is fresh, in `$OUT/notes-<section>.md`.

### Subagents (optional, `deep` or big projects)

Use subagents when the project has more than ~60 entities or ~400 files in `lib/`, or when
`--depth deep` is set. Otherwise work inline. Split by section: **data model**, **interactions**,
**jobs**, **frameworks + services**, and **frontend** (UI apps). Each one gets the script outputs for its section, its
reference file, and the instruction to write `$OUT/notes-<section>.md` in the assessment format.
Tell each one it's read-only. At most 5 agents. Don't respawn an agent for the same section; if one
fails, do that section inline.

| Role | Used for | Claude Code (Agent `model`) | Other tools |
|---|---|---|---|
| `standard` | frameworks + services, jobs | `sonnet` | default model |
| `strong` | data model, interactions | `opus` | strongest model, high reasoning |

Without subagent support, do the sections one after another, keeping only each notes file between
sections.

## Step 3: Draw

- **ER:** from `er-overview.mmd` and `er-<group>.mmd`, per `references/data-model.md`.
- **Interactions:** system context flowchart, domain dependency flowchart, and 1–3 sequence
  diagrams, per `references/interactions.md`. Write these by hand from what you traced; the raw
  flowchart in `flows.md` is input.
- **Jobs:** job dependency flowchart, if jobs enqueue other jobs.

Keep each diagram under ~25 nodes (ER overviews may be bigger). Check every block against the Mermaid
tips in `references/report-template.md`, and render it if your tool can.

## Step 4: Report

Write `$OUT/architecture-report.md` from `references/report-template.md`. Sections 1–7 each end with
their Strengths / Weaknesses / Recommendations (section 7, Frontend, only for UI apps). Section 8 merges all recommendations into one ranked
roadmap, and the executive summary goes at the top. Keep the raw script outputs in the folder as the
appendix.

In chat, give: the architecture in one line, the top 3 strengths, the top 3 risks, the top 5
recommendations with effort, and the report path. If your tool can publish or render pages (for
example, Claude Code artifacts), offer that once. Mermaid renders on GitHub and GitLab as is.

## Related

The `elixir-review` skill in CamelotKit does a ranked bug and risk audit (money loss, security,
performance, locking). This skill describes and judges the structure. When this report finds a
High-impact risk in code, suggest `elixir-review audit` for a full check.
