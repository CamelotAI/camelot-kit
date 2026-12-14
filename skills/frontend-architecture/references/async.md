# Client async and background work (report section 6)

The frontend equivalent of a jobs table: everything the client does over time rather than in direct
response to a click. Input: `runtime.md` (timers, sockets/streams, workers, global listeners,
observers, network), the LiveView socket setup in the entry file, and lazy imports in `modules.md`.

## The table

| Work | Kind | Where | Starts when | Stops when | Interval / trigger | Talks to | Cleanup |
|---|---|---|---|---|---|---|---|

Kinds: polling (`setInterval` + fetch), timer (`setTimeout` chains), socket/stream (LiveSocket,
channel, WebSocket, EventSource), service worker / web worker, global listener (scroll, resize,
visibility, `phx:` events), observer (Intersection, Mutation, Resize), animation loop
(`requestAnimationFrame`), lazy chunk load, background sync, retry loop.

Fill *Starts when* and *Stops when* from the code, not from names. A recurring piece of work with no
stop (no `clearInterval`, no `destroyed()`/cleanup, no `visibilitychange` pause) is the client
version of a runaway job.

Also list the socket setup: LiveSocket params, `longPollFallbackMs`, reconnect and join timeouts,
`phx-disconnected`/`phx-connected` handling, and the channels joined.

## What to look for

**Leaks and cost**

- Intervals and global listeners started in `mounted()`/`useEffect`/`onMount` with no matching
  cleanup. In LiveView every navigation remounts hooks, so each leak multiplies.
- Polling where the server already pushes (LiveView, channels, SSE). Polling that keeps going in
  background tabs.
- Animation loops or observers running for elements that left the DOM.
- Retry loops with no backoff or cap, against your own backend or a third-party API.

**Resilience**

- No handling of socket disconnects: what the user sees, and whether client state survives.
- Service workers with no update or versioning strategy (stale app after a deploy).
- Work that depends on timers for correctness (debounce as a lock, `setTimeout(…, 0)` to wait for the
  DOM) instead of events or LiveView lifecycle callbacks (`updated()`, `phx:page-loading-stop`).

**Performance**

- Heavy work on the main thread (big JSON parse, chart rendering, markdown) that could be lazy-loaded
  or moved to a worker.
- Lazy chunks: are heavy widgets (editors, charts, maps) behind dynamic `import()`?
