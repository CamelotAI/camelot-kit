---
name: frontend-architecture
description: Investigate the JS/frontend architecture of a web app with a UI. Covers Phoenix LiveView (including colocated hooks), Hotwire/Stimulus, htmx, Inertia, islands, React/Vue/Svelte SPAs and Next/Nuxt/SvelteKit. Maps the stack, build and bundle sizes, the client's outside services and scripts, the client data model, module and hook graphs, client↔server event and API contracts, and client async work (timers, sockets, workers). Writes a report with Mermaid diagrams and strengths, weaknesses and recommendations for each part. Use when asked to explain, map, diagram or assess the frontend or JS side of an app.
compatibility: Needs Node 18+ for scripts/inspect.mjs (no npm install). Without Node, the skill reads the code directly. Works in any Agent Skills harness (Claude Code, Codex, Gemini CLI, Antigravity, Kimi Code).
---

# Frontend architecture

Maps the JS side of a web app and judges it. Part of [CamelotKit](../../README.md). It runs on its own,
and `elixir-architecture` calls it for the UI part of an Elixir report.

Invocation: `frontend-architecture [path] [--depth quick|standard|deep] [--out DIR]`.

- `quick`: script plus the report, with one flow traced.
- `standard` (default): every section, 1–3 traced flows, every flagged contract row confirmed.
- `deep`: also reads every hook, store and API module, and builds the assets for sizes (after asking).

`<skill-dir>` means the directory that contains this `SKILL.md`. Skill files:

| Path | Use |
|---|---|
| `scripts/inspect.mjs` | One Node script with no dependencies. Writes `stack.md` (packages by role, configs, esbuild/tailwind config, built sizes), `modules.md` (modules incl. Phoenix colocated hooks, kinds, groups, import graph, cycles, dead code), `contracts.md` (LiveView hooks and events on both sides, HTTP endpoints, GraphQL, channels, islands), `runtime.md` (network, sockets, timers, storage, workers, listeners, state, HTML sinks, script tags, CSP) |
| `references/assessment.md` | Strengths / Weaknesses / Recommendations format |
| `references/stack.md` | Sections 1–2: rendering model, build, outside services, scripts and keys |
| `references/data-and-modules.md` | Sections 3 and 5: client data model diagram, module/component/hook tables |
| `references/interactions.md` | Section 4: diagrams, client↔server contracts, boundary checks |
| `references/async.md` | Section 6: timers, polling, sockets, workers, leaks |
| `references/report-template.md` | Report layout (section 7) and Mermaid tips |

## Ground rules

1. **Read-only.** Don't edit code, install packages or push. The script only reads files.
2. **Ask before** building assets (`mix assets.deploy`, `npm run build`), running `npm install`, or
   opening the app in a browser. Building writes to the build output folder.
3. **Evidence.** Every strength and weakness names a `path:line` or a script table row. The script is
   regex-based: confirm every flagged row (unused hook, missing handler, leak) in the code before you
   report it.
4. **Workspace:** `.review/<YYYY-MM-DD>-frontend/` in the repo root (or `--out`). Add `.review/` to
   `.git/info/exclude`.
5. **Asking the user:** use your tool's question UI if it has one. Otherwise ask in chat and wait.

## Step 1: Collect

From the repo root:

```bash
node <skill-dir>/scripts/inspect.mjs "$OUT"          # --depth 4 for deep folder trees
```

It walks the whole repo (skipping `node_modules`, build output, `deps`, `_build` and `vendor`). It also
reads JS embedded in server templates (Phoenix `ColocatedHook`/`ColocatedJS`). It resolves aliases
from `tsconfig`/`jsconfig` paths, Vite configs and Phoenix `--alias:` esbuild args.

Then read: the entry files, each `package.json`, the bundler config, the root layout template, and the
router (server or client).

If Node isn't available, build the same tables by reading `package.json`, the entries, the hooks and
the templates (`grep -rn 'phx-hook\|pushEvent\|handleEvent\|handle_event\|push_event'`). Note it in
the report's *Inputs* line.

## Step 2: Understand

1. **Rendering model and stack** (`references/stack.md`). Name the model first. Split the repo into
   frontends if there are several (e.g. a LiveView app plus a Next.js CMS) and keep them apart in
   every section.
2. **Outside dependencies** (`references/stack.md`): the service table, script tags, CSP and any
   keys exposed to the browser.
3. **Client data model and modules** (`references/data-and-modules.md`).
4. **Interactions and contracts** (`references/interactions.md`). Confirm each flagged
   `contracts.md` row and trace 1–3 key flows end to end.
5. **Async work** (`references/async.md`). Fill starts/stops/cleanup from the code.

Write Strengths, Weaknesses and Recommendations per section into `$OUT/notes-<section>.md` as you go.

### Subagents (optional)

Only for `deep` or more than ~300 modules: one agent each for **stack + outside**, **data +
modules**, **interactions + async**. At most 3 agents, all read-only. Use a `standard` model for
the first and a `strong` model for the other two (Claude Code: `sonnet` / `opus`). Without subagents,
do the sections in order, keeping only the notes files between them.

## Step 3: Draw

Per `references/report-template.md`: a data-ownership diagram (section 3), the frontend context and
module dependency flowcharts and 1–3 sequence diagrams (section 4), and a job-like flowchart for async
work if chains exist. Keep each under ~25 nodes, check the Mermaid tips, and render if you can.

## Step 4: Report

Write `$OUT/frontend-report.md` from `references/report-template.md`, keeping the script outputs as
the appendix. In chat, give: the rendering model and stack in one line, the top 3 strengths, the top
3 risks, the top 5 recommendations with effort, and the report path. If your tool can publish or
render pages, offer that once.

When called from `elixir-architecture`, write into that run's workspace as `frontend-*.md` and return
the executive summary and the section 1, 4 and 7 findings for its *Frontend* section.
