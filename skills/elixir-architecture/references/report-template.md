# Report template (`architecture-report.md`)

Write the report in Markdown with Mermaid blocks, so it renders on GitHub, GitLab, in most editors and
in Obsidian. Each numbered section ends with Strengths, Weaknesses and Recommendations in the format
of `assessment.md`.

```
# Architecture: <project> — <YYYY-MM-DD>

Commit `<short sha>` · Elixir <x> / OTP <y> · <n> files, <n> lines in lib/ · Scope: <whole repo | path>
Inputs: stack.sh ✓ · introspect.exs ✓|✗ (why) · flows.sh ✓|✗ · frontend inspect.mjs ✓|✗|n/a · DB ✗

## Executive summary
- What the system does, in two sentences (inferred from the code; say so)
- Architecture in one line, e.g. "Phoenix LiveView monolith, Ash domains on Postgres, Oban for
  scheduling, ClickHouse for analytics, 3 external APIs"
- Top 3 strengths
- Top 3 risks, each with its impact level
- Top 5 recommendations, with effort

## 1. Frameworks and architecture-level dependencies
Table by role (role, library, version, behind latest by). Dev and test tools in one line.
Strengths / Weaknesses / Recommendations

## 2. Outside dependencies
Service table (service, kind, how reached, env var, used for, required at boot).
Schedulers and cron table.
Strengths / Weaknesses / Recommendations

## 3. Data model diagram
Overview erDiagram, then per-store or per-domain diagrams.
Strengths / Weaknesses / Recommendations

## 4. Components, interactions and data flows
System context flowchart · domain dependency flowchart · 1–3 sequence diagrams of key flows.
Entry points table (public / authenticated / admin / API / webhook, with route counts).
Strengths / Weaknesses / Recommendations

## 5. Schemas
Summary table (module, kind, store, table, fields, relationships, protection).
Per-entity tables (fields: name, type, null, key; relationships: name, kind, target, keys),
or a pointer to the appendix for large models.
Strengths / Weaknesses / Recommendations

## 6. Background jobs
Jobs table · queues table · job dependency flowchart (if chains exist) · loop answers for each
recurring job (fires when / stops when / cost per run).
Strengths / Weaknesses / Recommendations

## 7. Frontend (UI apps only)
Rendering model and stack in one line, the stack table, bundle sizes if built.
Client ↔ server contract problems (events with no handler or listener, unknown endpoints).
Client async work with no cleanup. Link to `frontend-report.md` for the full analysis.
Strengths / Weaknesses / Recommendations

## 8. Summary and roadmap
| # | Recommendation | Fixes | Impact | Effort | Section |
Ordered: High impact first, then by effort (S before L).
Phases: now (High, S/M) → next quarter (structural) → later (nice to have).

## Appendix
Links to the raw files in this folder: stack.md, schemas.md, er-*.mmd, jobs.md, routes.md, flows.md, and
frontend/ (frontend-report.md, stack.md, modules.md, contracts.md, runtime.md).
Assumptions and anything that couldn't be checked.
```

## Mermaid tips

- Node ids: letters, digits and `_` only. Put the display text in quotes: `repo["Repo (Postgres)"]`.
- Edge labels with spaces or symbols go in quotes inside pipes: `a -->|"HTTP, 5 s timeout"| b`.
- `erDiagram` attribute types are one word (`array_String`, not `{:array, String}`), and an attribute
  line is `type name PK|FK "comment"`.
- Don't use `end` as a node id (it closes a subgraph). Avoid parentheses in unquoted labels.
- If the tool can render (Mermaid CLI `mmdc`, a preview, a published page), render each diagram once
  to catch syntax errors. Otherwise re-read every block for the rules above.
