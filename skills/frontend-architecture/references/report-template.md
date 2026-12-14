# Report template (`frontend-report.md`)

Markdown with Mermaid blocks. Each numbered section ends with Strengths, Weaknesses and
Recommendations in the format of `assessment.md`. If the repo has several frontends, either repeat
sections 1–6 per frontend or add a *Frontend* column to every table, whichever reads better.

```
# Frontend architecture: <project> — <YYYY-MM-DD>

Commit `<short sha>` · <n> JS/TS modules (<n> colocated) · Frontends: <list with rendering model>
Inputs: inspect.mjs ✓|✗ · build sizes ✓|✗ · browser run ✗

## Executive summary
- Rendering model and stack in one line, e.g. "Phoenix LiveView with 15 colocated hooks, esbuild,
  Tailwind 4 + daisyUI, ApexCharts loaded on demand; plus a Next.js/Payload CMS"
- Top 3 strengths · top 3 risks (with impact) · top 5 recommendations (with effort)

## 1. Stack, rendering model and build
Per-frontend table: framework, state/data, router, CSS, bundler, TS, package manager, Node, tests.
Bundle sizes, if a build was available.
Strengths / Weaknesses / Recommendations

## 2. Outside dependencies of the client
Service table (service, kind, reached from, how, config/key exposure, consent).
Script tags and CSP.
Strengths / Weaknesses / Recommendations

## 3. Client data model
Data ownership diagram (flowchart for server-rendered, classDiagram for SPA).
Client persistence table (storage keys, URL params, cookies).
Strengths / Weaknesses / Recommendations

## 4. Interactions and data flows
Frontend context flowchart · module dependency flowchart · 1–3 sequence diagrams.
Contract table: events/endpoints with problems (sent with no handler, pushed with no listener,
unknown routes).
Strengths / Weaknesses / Recommendations

## 5. Modules, components and hooks
Kinds and groups tables · hooks or components table · largest modules · dead code.
Strengths / Weaknesses / Recommendations

## 6. Client async work
Async work table (kind, where, starts, stops, interval, talks to, cleanup) · socket setup.
Strengths / Weaknesses / Recommendations

## 7. Summary and roadmap
| # | Recommendation | Fixes | Impact | Effort | Section |
Phases: now → next quarter → later.

## Appendix
Raw files in this folder: stack.md, modules.md, contracts.md, runtime.md. Assumptions.
```

## Mermaid tips

- Node ids: letters, digits and `_`. Display text in quotes: `app["app.js (entry)"]`.
- Quote edge labels with symbols: `hook -->|"pushEvent('load')"| lv`.
- Paths and module names with `/`, `.`, `#` or `@` go in quoted labels, never in ids.
- `sequenceDiagram` participants: `participant LV as "CasinosLive"`. Use `-)` for async messages
  (push events, broadcasts) and `->>` for request/response.
- Render each diagram once if your tool can (Mermaid CLI `mmdc`, a preview, a published page).
