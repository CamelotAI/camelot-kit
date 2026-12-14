# Client data model and module tables (report sections 3 and 5)

Input: `modules.md`, `contracts.md`, `runtime.md` (*state*, *storage*), store and context modules,
API types (`*-types.ts`, generated GraphQL/OpenAPI types), and the templates that feed hooks.

## 3. Client data model diagram

The frontend equivalent of a DB schema is **what data lives on the client, where it comes from and who
owns it.** Draw one diagram per frontend:

- **Server-rendered (LiveView, Hotwire, htmx):** the server owns the state. Draw a `flowchart LR`:
  assigns / server state → rendered markup (`data-*` attributes, hidden inputs, JSON in
  attributes) → hooks or controllers that read them (the *reads dataset* column in `contracts.md`) →
  events back to the server. Add client-only state: `localStorage`/`sessionStorage` keys, URL params,
  and module-level variables in hooks.
- **SPA / SSR / islands:** a `classDiagram` of the main client entities (from API types or stores),
  each with its fields and its source (which endpoint or query), plus the stores or contexts that
  hold them. Mark cached server data (TanStack Query, SWR, Apollo) apart from true client state.
- Show persistence: what survives a reload (storage, URL, cookies) and what doesn't.

Keep each diagram under ~25 nodes. Group by feature if it's bigger.

## 5. Module, component and hook tables

Lead with the *Kinds* and *Groups* tables from `modules.md`. Then add the table that fits the model:

- **LiveView:** the hooks table from `contracts.md`: hook, where it's defined (colocated or
  `assets/js`), where it's used, events pushed and handled, `data-*` it reads, cleanup.
- **React/Vue/Svelte:** components by feature folder: name, lines, props or inputs (read the main
  ones), stores and contexts used, data fetching, and whether it's a page/route, a feature component
  or a shared UI primitive.
- **Stimulus/Alpine/web components:** controller or element name, targets/values, where it's used.

For big apps (over ~80 modules), keep the full table in `modules.md` and put the top 20 by size or
fan-in, plus every module with a finding, in the report.

## What to look for

**Ownership and duplication**

- The same server data held in two places (a store *and* a query cache, or a hook that keeps a copy
  of what the server already renders). One of them goes stale.
- Server state copied into global stores by hand where a query cache would handle refetch and
  invalidation.
- LiveView: hooks that render markup the server could render, or that keep state the server needs
  (the server can't see it after a reconnect).
- `data-*` attributes carrying large JSON blobs on every render (re-sent on each diff).
- `localStorage` used for anything security-relevant (tokens), or read without a version or schema.

**Module health**

- Modules over ~400 lines, and "utils" files that everything imports.
- Import cycles (`modules.md`).
- Modules nobody imports (*Not imported anywhere*): dead code, or loaded in a way that should be
  documented.
- Hooks that are unused, or `phx-hook` names with no definition.
- Hooks or components that add global listeners, intervals or observers with no cleanup
  (`destroyed()`, `useEffect` cleanup, `onUnmounted`): leaks on LiveView navigation or route changes.
- Types: hand-written API types that drift from the backend, where they could be generated
  (OpenAPI, GraphQL codegen, AshTypescript, Payload types).
