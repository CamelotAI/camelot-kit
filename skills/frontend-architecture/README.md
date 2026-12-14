# frontend-architecture

An architecture investigation skill for the JS side of web apps with a UI. It covers Phoenix LiveView
(including colocated hooks), Hotwire/Stimulus, htmx, Inertia, islands (live_svelte, live_vue,
live_react), React/Vue/Svelte SPAs, and Next/Nuxt/SvelteKit. It produces one Markdown report with
Mermaid diagrams:

1. Stack, rendering model, build and bundle sizes
2. Outside dependencies of the client: APIs, analytics, CDNs, script tags, CSP, keys exposed to the
   browser
3. Client data model: who owns which data, and what persists
4. Interactions and data flows, including client↔server contracts (LiveView events both ways, HTTP
   endpoints, channels)
5. Tables of modules, components and hooks
6. Table of client async work: timers, polling, sockets, workers, observers, with their cleanup
7. A summary with a ranked roadmap

Every section ends with strengths, weaknesses (with impact) and recommendations (with effort).

Part of CamelotKit. Install it with the repo's top-level `install.sh`. `elixir-architecture` uses it
for the frontend section of its report when both are installed.

## Invoke

| Tool | Example |
|---|---|
| Claude Code | `/frontend-architecture` |
| Kimi Code | `/skill:frontend-architecture` |
| Codex, Gemini CLI, Antigravity | "use the frontend-architecture skill on this repo" |
| Camelot task | Put the same sentence in the task description |

Output: `.review/<date>-frontend/frontend-report.md`, next to the raw script outputs.

## How it works

`scripts/inspect.mjs` is one Node 18+ file with no dependencies, so it needs no `npm install`. It walks
the repo and parses imports with regexes. It resolves aliases from tsconfig, Vite and Phoenix esbuild
args, and it reads JS inside Phoenix `ColocatedHook`/`ColocatedJS` script tags. For Phoenix apps, it
matches `phx-*` bindings, `JS.push`, `pushEvent`, `handleEvent` and `phx:` listeners against
`handle_event` and `push_event` in the Elixir code. That flags events with no handler and pushes with
no listener. Results are leads: the skill tells the agent to confirm each one in the code.

## Layout

```
SKILL.md                          workflow (entry point)
scripts/inspect.mjs               stack, modules, contracts, runtime → 4 Markdown files
references/assessment.md          strengths / weaknesses / recommendations format
references/stack.md               sections 1–2 checklist
references/data-and-modules.md    sections 3 and 5 checklist
references/interactions.md        section 4 checklist and contracts
references/async.md               section 6 checklist
references/report-template.md     report layout and Mermaid tips
```
