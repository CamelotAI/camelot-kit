# Interactions and data flows (report section 4)

Input: `flows.md` (from `scripts/flows.sh`), `routes.md`, `stack.md`, `jobs.md`, `application.ex`.

## Diagrams to draw

Draw two or three Mermaid diagrams. Each must fit on a screen, so aim for at most ~25 nodes. The raw
flowchart in `flows.md` is input, not output.

1. **System context (container level).** Users and other actors → entry points (browser/LiveView,
   REST/GraphQL API, webhooks, admin, cron) → the app's main domains → data stores and external
   services. Use `flowchart LR` with subgraphs for *Clients*, *Web*, *Domain*, *Background*, *Stores*,
   *External*. Label edges with the protocol or mechanism (HTTP, WebSocket, Oban job, PubSub, SQL).
2. **Domain dependencies.** The domains/contexts from `flows.md`, edges weighted by reference count,
   compile-time edges thick. Drop groups with under ~3 files into their nearest parent and note it.
3. **Key flows (one to three).** `sequenceDiagram` for the flows that matter most to the business:
   the main write path (e.g. checkout, ingest, task dispatch) and any flow that crosses a job or an
   external API. Trace them in the code. Start at the route or worker, and follow the calls
   through the domain into the store and back to the user (PubSub broadcast → LiveView update).

## How to read the inputs

- `routes.md`: which pipelines guard which routes. Group into public / authenticated / admin / API /
  webhook.
- `flows.md` groups: fan-in (used by) high = a shared kernel; fan-out high = an orchestrator. A group
  high on both is a hub that every change touches.
- `flows.md` cycles: compile-connected cycles cause long recompiles and usually show a boundary
  violation.
- Supervision tree: what starts at boot, the order, and which children talk to the outside.
- PubSub topics in `stack.md`: who publishes and who subscribes. Draw them as dashed edges.

## What to look for

**Boundaries**

- Web modules calling `Repo` or building `Ecto.Query` (see *Layering shortcuts* in `flows.md`) instead
  of going through a context or an Ash code interface.
- Domain modules referencing the web layer (`AppWeb.Endpoint.broadcast`, URL helpers, components).
- Ash: callers using `Ash.read!/Ash.create!` with raw resources from outside the domain instead of the
  domain's code interface.
- Contexts reaching into another context's schemas or private modules. Suggest the `boundary` library
  to enforce rules in CI.

**Coupling and change cost**

- Compile-time cycles, and the files with many `(compile)` edges (macros, `use` of big modules,
  struct pattern matches across contexts).
- Hub groups (high fan-in and fan-out).
- A LiveView or controller over ~500 lines doing domain work.

**Runtime**

- Synchronous external calls in the request path, or inside a transaction.
- Singleton GenServers that every request goes through (a bottleneck, and in a cluster a per-node
  copy that may disagree).
- Processes started outside a supervisor (`spawn`, `Task.start` without a `Task.Supervisor`).
- PubSub broadcasts with no subscriber, or subscribers whose topic nobody publishes.
- `local_broadcast` or ETS state in a clustered deployment where the data must reach every node.
