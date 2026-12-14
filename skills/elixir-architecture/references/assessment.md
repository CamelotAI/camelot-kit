# Assessment format

Every section of the report (frameworks, outside dependencies, data model diagram, interactions, schema
tables, jobs) ends with the same three blocks. This file defines them; the area references list what
to look for.

## Strengths

Things the project does well, that a change should keep. Each one names its evidence:

```
- **Postgres constraints back every Ash identity.** `unique_index` in each migration matches the
  resource's `identities` (`lib/app/accounts/user.ex:40`), so races can't create duplicates.
```

Two to six per section. Don't pad: "uses Phoenix" is not a strength, "every LiveView mounts through one
`on_mount` auth hook" is.

## Weaknesses

Problems with a **consequence**, each tied to code or config:

```
- **[High] Oban cron and AshOban schedulers both poll `tasks` every minute.** `config/config.exs:52`,
  `lib/app/board/task.ex:310`. Two scans of a growing table per minute; at 1M rows each takes ~2 s
  and holds a pool connection.
```

Impact levels:

| Level | Meaning |
|---|---|
| **High** | Will cause an outage, data loss, money loss or a security hole, or blocks the next big change |
| **Medium** | Costs speed, reliability or developer time every week |
| **Low** | Friction, inconsistency, missing docs |

No consequence, no weakness. Style issues that a formatter or Credo enforces are not architecture.

## Recommendations

One per weakness that's worth fixing, plus optional improvements, in priority order:

```
1. **Move the dispatch scheduler off the per-minute scan** (fixes: dispatch polling · effort M).
   Trigger dispatch from the state change with an AshOban `run_oban_trigger` change, and keep a
   5-minute cron as a safety net.
```

Effort: **S** (under a day), **M** (a few days), **L** (a week or more, or needs a migration plan).
A recommendation says what to change and roughly how, not just "improve X". Name the library or
pattern if one fits (e.g. `Oban.Pro.Workflow`, `Ash.Reactor`, `boundary`, `Ecto.Multi`).

## Confidence

Mark anything you inferred without reading the code that proves it, e.g. "(inferred from config, not
traced)". If a script failed (no compile, no DB), say which sections rely on grep alone.
