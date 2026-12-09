# Performance and latency

Priority 3. Code reading finds candidates. Production evidence (`prod-evidence.sql`, APM, Ecto telemetry) decides which ones matter.

## How to hunt

- Follow a hot request path end to end: router → controller or LiveView → context → queries.
- Count queries per request, and look for a query inside `Enum.map`/`for`, components, or resolvers.
- List processes on the request path: `GenServer.call` targets, `Task.async`, registries.
- In an audit, map the top `pg_stat_statements` entries back to code first.

## Checklist

### Database

- [ ] No N+1: queries inside `Enum.map`/`for`, LiveView components, `Phoenix.Component` functions, or Absinthe resolvers. Use `preload`, joins, or Dataloader.
- [ ] No unbounded queries: `Repo.all` on growing tables without `limit`/pagination. Batch jobs use `Repo.stream` (inside a transaction) or keyset pagination.
- [ ] Indexes exist for FKs and for the columns used in `where`/`order_by`/`join` of hot queries. Composite index order matches the query.
- [ ] `select` only the needed fields on wide tables or large JSON/text columns.
- [ ] Counting: no `length(Repo.all(...))`. Use `Repo.aggregate(:count)`. No `Repo.exists?` done with `Repo.all`.
- [ ] Slow aggregates are not computed per request. Use a materialised view, cache, or counter cache.

### LiveView

- [ ] `mount/3` runs twice (once disconnected, once connected), so gate expensive work and PubSub subscriptions behind `connected?(socket)`, or use `assign_async`/`start_async`.
- [ ] Large or growing lists use **streams**, not assigns. Assigns stay small (no whole tables, no big binaries).
- [ ] `handle_params` doesn't reload everything on every patch. `handle_event` doesn't re-query the whole page for a small change.
- [ ] PubSub broadcast volume: one change doesn't fan out to every connected user with a full re-query each.
- [ ] Components: no queries in function components. `assign_new` is used correctly (only for values shared from the parent/conn).

### Processes and OTP

- [ ] No single-GenServer bottleneck serialising hot requests. Use ETS reads, a pool, or partitioning (`PartitionSupervisor`).
- [ ] `GenServer.call` timeouts are explicit on slow paths. No unbounded mailboxes (casts faster than the handler can process).
- [ ] Work is supervised: `Task.Supervisor.async_nolink` or Oban instead of bare `spawn`/`Task.async` for fire-and-forget work.
- [ ] ETS tables have an owner process and a size or TTL bound. Caches have invalidation.
- [ ] Large binaries are not copied between processes in hot loops. Messages stay small.

### External calls

- [ ] HTTP clients have explicit connect and receive timeouts and bounded retries with backoff (Req `retry:`, `max_retries:`).
- [ ] Slow external calls are off the request path where possible (Oban, `start_async`).
- [ ] Connection pools (Finch) are sized for the concurrency.

### Oban

- [ ] Queue concurrency fits the DB pool and the downstream rate limits. Long jobs don't starve short ones in the same queue.
- [ ] Pruner is configured (otherwise `oban_jobs` bloats). Job args are small.

## Sweep (cheap pass over all files)

`Repo.` calls inside `Enum.map`/`Enum.each`/`for`. `Repo.all(` without `limit` on schemas that look large (events, logs, messages). `def mount` that queries without `connected?`. `assign(socket, :items, ...)` with lists. `Task.async` outside a supervisor. `GenServer.call(` without a timeout in web code.
