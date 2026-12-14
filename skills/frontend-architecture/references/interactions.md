# Interactions and data flows (report section 4)

Input: `modules.md` (groups, edges, flowchart, cycles), `contracts.md` (hooks, events, HTTP
endpoints, channels, islands), the entry files, the router (server or client).

## Diagrams to draw

The raw flowchart in `modules.md` is input. Draw two or three diagrams of at most ~25 nodes each:

1. **Frontend context.** Browser → entry bundles (`app.js`, route chunks) → main groups (hooks,
   components, stores, API client) → the server (LiveView socket, REST/GraphQL, channels) and third
   parties (analytics, CDNs). Label edges with the mechanism: WebSocket, `fetch`, `pushEvent`,
   `push_event`, dynamic `import()`.
2. **Module dependencies.** Groups from `modules.md` and the top packages, with lazy imports as
   dashed edges. Drop tiny groups into their parent.
3. **Key flows (one to three)** as `sequenceDiagram`, traced in the code. Pick the main user action
   (search, submit, checkout) and any flow that crosses client and server more than once. For
   LiveView: the click → `phx-click` → `handle_event` → assigns → diff → hook `updated()` →
   `pushEvent` reply chain. For SPAs: the click → store → API call → cache update → re-render chain.

## Client ↔ server contracts

`contracts.md` lists every event and endpoint name found on each side. Confirm each flagged row in
the code before you report it:

- **sent, no handler:** a `phx-*` binding or `pushEvent` with no literal `handle_event` clause. Check
  the component's `phx-target`, attributes passed down (`phx-click={@on_click}`) and catch-all
  clauses. If it's real, it crashes the LiveView or does nothing.
- **pushed, no listener:** `push_event` that no hook or `phx:` window listener handles. The update is
  lost silently.
- **handler, no client sender found:** often a dynamic binding. It's dead code only if nothing
  passes that name.
- For SPAs: map the HTTP endpoints called from the client to the server routes (`mix phx.routes`,
  `rails routes`, the OpenAPI spec). List calls to routes that don't exist, and API routes the
  client never uses.

## What to look for

**Boundaries**

- A clear data layer: API calls in one client module or hook per feature, or scattered `fetch` calls
  with URL strings repeated across components.
- Event names as string literals repeated on both sides with no shared constant or type. A typo
  fails silently.
- Hooks or components reaching into the DOM outside their element (`document.querySelector`) and
  so coupling to other components' markup.
- Globals on `window` used as a message bus.

**Runtime behaviour**

- LiveView: `phx-update="ignore"` regions without a stable `id`, hooks that fight morphdom updates,
  and client state lost on reconnect.
- Duplicate fetching: the same request from several components with no shared cache.
- Waterfalls: sequential awaits on independent requests, or route chunks that load data only after
  their code loads.
- No loading or error states for async calls, and `catch` blocks that swallow errors.
- Optimistic updates with no rollback.
