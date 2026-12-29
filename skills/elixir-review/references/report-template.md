# Report formats

## Severity

| Level | Meaning | Examples |
|---|---|---|
| **P0 Blocker** | Money loss, data loss, an exploitable hole, an outage | Unbounded paid loop, missing authz on a mutation, migration locking a hot table, non-idempotent payment webhook |
| **P1 Must fix** | A bug or risk that will bite in normal use | N+1 on a main page, HTTP call inside a transaction, check-then-insert race, missing rate limit on OTP |
| **P2 Should fix** | Performance, maintainability, or a missing test on a risky path | God context, no timeout on a client, missing index on a medium table |
| **P3 Nit** | Naming, small readability issues | Only if no tool enforces it, and only a few |

Verification label on each P0/P1: **CONFIRMED** (path traced, reachable), **PLAUSIBLE** (likely, not fully traced). REFUTED findings are dropped.

## Finding format

```
### [P1] HTTP call to Stripe inside Repo.transaction — CONFIRMED
`lib/app/billing.ex:142`
**Scenario:** when Stripe is slow (p99 ~8 s), each checkout holds a DB connection and the
row lock on `accounts` for the whole call. With pool_size 10, 10 slow checkouts exhaust
the pool, and every request queues (Ecto queue_time spikes).
**Fix:** create the PaymentIntent before the transaction. Store its ID, then write in a
short transaction. Or move it to an Oban job with an idempotency key.
**Confidence:** high · pre-existing: no
```

## PR review layout (`review.md`)

```
# Review: <PR title> (#N)
**Verdict:** BLOCKED | REQUIRES CHANGES | PASS WITH WARNINGS | PASS
**Intent:** <one sentence>  ·  **Size:** +A/−D in F files  ·  **Gate:** green | failing (<tools>)
**Risk flags:** money, loops, ...   ·   **Specialists run:** ...

## Loops and triggers
| Loop | Fires when | Stops when (durable? reachable?) | Cost per pass |

## Findings
<P0 → P3, finding format>

## Pre-existing issues (not blocking)
<short list>

## Checked, no issues
<areas checked with nothing found, one line each>

## Fix loop (only with --fix)
**Verdict before → after:** REQUIRES CHANGES → PASS WITH WARNINGS  ·  **Rounds:** n/max  ·  **Start commit:** <sha>  ·  **Stopped because:** done | max rounds | no progress | check failed
| Finding | Status | Change | Test added |
|---|---|---|---|
| [P1] HTTP call inside transaction (`lib/app/billing.ex:142`) | FIXED | moved call before the transaction | `test/app/billing_test.exs:88` |
| [P0] ... | STILL OPEN / needs decision: <why> | ... | ... |
New findings from the fixes: <list or "none">  ·  Not committed. Log: `fix-log.md`
```

## Audit report layout (`audit-report.md`)

```
# Audit: <project> — <date>

## Executive summary
- Top 3 risks in business terms (money, downtime, breach, delivery speed)
- Counts: P0 n · P1 n · P2 n · P3 n
- Overall: <2–3 sentences>
- Assumptions and scope limits (what was not available: prod DB, billing, ...)

## Tool baseline
| Check | Result | Notes |   (from quality.sh. Include disabled or skipped checks)
Versions: Elixir/OTP, Phoenix, Ecto, LiveView, Oban, Ash, Absinthe (and how far behind each is)

## System map
Contexts/domains, Oban queues and cron, GenServers, integrations, LLM call sites, routes summary.

## Findings
| ID | Sev | Area | Location | Scenario (short) | Fix | Effort S/M/L | Verified |
Then full write-ups for every P0 and P1 in the finding format.

## Production evidence
Top queries → code, lock waits/deadlocks, Oban anomalies, error hot spots, LLM spend. (Or "not provided".)

## Fix plan
1. This week: all P0s
2. Quick wins: high severity, effort S
3. Structural: boundaries, test strategy, migrations policy
4. CI additions (see tooling.md) so these issues don't come back
```
