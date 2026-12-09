# Money loss: loops, triggers, money handling

Priority 1. This is the class of bug from "$63 in One Night" (t0ha.dev, 2026-09-18). An AshOban trigger re-dispatched an AI agent every 2 minutes for 8 hours. The guard was unreachable, the attempt counter was reset to 0 on every pass, and an optional step inside a `with` chain silently stopped the flow. The diff passed human review because it "looked fine".

## How to hunt

- Find every repeating thing: `use Oban.Worker`, `Oban.insert`, the Oban `Cron` plugin config, `trigger :` (AshOban), `Process.send_after`, `:timer.send_interval`, `Quantum`, `Stream.repeatedly`, recursive `handle_info` loops, webhook handlers that enqueue work, and `snooze` returns.
- For each one, trace the **stop condition** to where it is stored. Then read every `cond`/`case`/`with` that sits on the path to it.
- Find every money-shaped field: `price amount balance credit cost charge refund payout invoice fee currency cents tokens quota`. Then find every place it is written.
- Find external paid calls: payment providers, LLM SDKs or HTTP calls to them, SMS and email providers, cloud APIs that are billed per call, containers or sandboxes started per job.

## Checklist

### Loops and triggers

- [ ] The stop condition is **durable**: a DB timestamp, counter or state, not process state or memory.
- [ ] The stop condition is **reachable**: no earlier `cond`/`case` clause catches the same case first.
- [ ] Guards and counters are never reset inside the branch they protect (e.g. `request_changes(task, comments, 0)`).
- [ ] Level-triggered checks ("PR has CHANGES_REQUESTED", "status is pending") also require "newer than the last action we took" (`updated_at > last_dispatched_at`, a seen-at marker). Edge-triggered is safer than level-triggered.
- [ ] Positive and terminal states are checked before negative ones (APPROVED before CHANGES_REQUESTED, done before retry).
- [ ] Optional steps don't sit in a `with` chain whose `else` logs and silently stops the main flow. Make them best-effort (`{:ok, []}` on error) and say so in a comment.
- [ ] Malformed output from an external system or LLM goes to an error state with bounded retries. It is never treated as "try again from the top".
- [ ] Per-entity attempt cap, per-day budget, and an alert for anything expensive (LLM run, container, SMS, paid API).
- [ ] Oban `max_attempts` × the cost of one attempt is acceptable. Backoff is bounded. `{:snooze, n}` can't snooze forever. Cron frequency × the cost per run is acceptable.
- [ ] Fan-out is bounded: one event can't enqueue N jobs that each enqueue more jobs.

### Money handling

- [ ] Money is `Decimal` (`:decimal` column) or integer minor units. Never `:float`. Currency is stored with the amount. Rounding is explicit and done once.
- [ ] Payment, webhook and payout handlers are **idempotent**: they dedupe on the provider event ID with a **unique constraint** (not check-then-insert) and return 200 on duplicates.
- [ ] Balance, credit and quota changes are atomic: `update_all(inc: ...)` with a guard (`where: balance >= ^amount`), checking the affected-row count, or a row lock. No read–modify–write in Elixir.
- [ ] Double-submit protection: `phx-disable-with` on the client, plus a server-side idempotency key or state check.
- [ ] State machines reject invalid transitions (no double refund, no charge after cancel). Ash state machines and AshOban actions validate the current state.
- [ ] Oban jobs that move money store IDs in args (not structs), are idempotent, and handle unique conflicts (`job.conflict?`). The Basic engine's `insert_all` ignores per-job uniqueness. Oban OSS uniqueness can race inside transactions, so back critical uniqueness with a DB constraint.
- [ ] Periods and time: UTC storage, month-end and DST handling for billing, `DateTime` (not `NaiveDateTime`) for instants.
- [ ] User-triggered paid actions (SMS OTP, email, LLM prompts, exports) are rate-limited per user and per IP. SMS pumping is a known attack.
- [ ] Missing config or feature flags fall back to the cheap or safe behaviour, not the expensive one.
- [ ] Spend is observable: a counter or metric per run, task and user, with a threshold alert.

## Sweep (cheap pass over all files)

- `:float` near money words. Arithmetic on money with `+`/`*` on floats.
- `Repo.get` followed by `Repo.update` of a numeric field (read–modify–write).
- `with ... else _ -> :ok` or `else {:error, _} -> Logger...` that swallow errors.
- Workers with no `max_attempts` and no `unique` that call paid APIs.
- `send_after` loops with no stop clause.

## Always answer for each loop in scope

Fires when … / Stops when … (durable? reachable? never reset?) / One pass costs …
