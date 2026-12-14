# Background jobs (report section 6)

Input: `jobs.md` (from `scripts/introspect.exs`), `stack.md` *Schedulers and timers*, worker sources.

## The table

One row per job, in this shape:

| Job | Kind | Queue | Schedule | Triggered by | Calls / enqueues | Max attempts | Unique | Notes |
|---|---|---|---|---|---|---|---|---|

- **Kind:** Oban worker, Oban cron, AshOban trigger (with its scheduler), AshOban scheduled action,
  `send_after` loop, Quantum job, external cron.
- **Schedule:** the cron expression plus plain English ("every 2 min"). For event jobs, write
  "on demand".
- **Triggered by:** the code that enqueues it ("Enqueued from" in `jobs.md`, plus Ash changes and
  notifiers that call `run_oban_trigger` or `Oban.insert`). Open those files to confirm.
- **Calls / enqueues:** the external APIs, other jobs and PubSub topics the job touches. Together with
  *Triggered by* this gives the job dependency chain. If chains exist, draw them as a
  `flowchart LR` (job → job, labelled with the condition).
- Add the queue table: queue name, concurrency, which jobs use it, and the repo pool size next to the
  total concurrency.

For AshOban, the scheduler (cron, finds matching records) and the trigger worker (runs the action per
record) are two rows, or one row that says both.

## What to look for

**Loops and cost**

- For each recurring job, write down: fires when, stops when, cost per run. A stop condition that only
  lives in memory, or that the job itself can reset, is a High weakness.
- Per-minute schedulers that scan a growing table with no index on the `where` columns.
- Jobs that re-enqueue themselves (`snooze`, `{:error, _}` with high `max_attempts`, a new insert at
  the end of `perform`) with no cap.

**Correctness**

- No `unique` on jobs that are inserted from user actions or webhooks, so duplicates are possible.
- `perform/1` that isn't idempotent (charges, emails, external writes) with `max_attempts > 1`.
- Large args (whole structs, lists of ids) instead of an id to re-read.
- Jobs inserted outside the transaction that writes the data they need (use `Oban.insert` inside
  `Ecto.Multi`, or an Ash `after_action`).

**Operations**

- No `Oban.Plugins.Pruner` (the jobs table grows forever) or no `Lifeline`/`Reindexer`.
- All jobs in `default`, or one queue whose slow jobs starve fast ones.
- Total queue concurrency above the repo `pool_size`.
- Cron times that ignore timezone, and cron jobs that pile up after downtime.
- `send_after` loops in a clustered deployment that run on every node.
- No telemetry or alerting on discarded jobs.
