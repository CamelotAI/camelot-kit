# DB transactions, locking, deadlocks, migrations

Priority 4. In the ranking it comes after performance, but it often causes P0 outages. References: DockYard "You still need to care about locks with transactions" (2018), the Ecto `lock/3` docs, and excellent_migrations (github.com/Artur-Sulej/excellent_migrations).

## How to hunt

- List every transaction: `Repo.transaction`, `Repo.transact`, `Ecto.Multi`, Ash actions with `transaction? true`, Oban `insert` inside a Multi.
- For each one, list **everything that runs inside it**: queries, HTTP/LLM calls, `GenServer.call`, `Task.await`, PubSub broadcasts, file IO. And note **which rows or tables it locks, in what order**.
- Compare lock order across code paths that touch the same tables (e.g. transfer A→B vs B→A, parent-then-child vs child-then-parent).
- Read every migration in scope against the migration checklist.

## Checklist

### Transactions

- [ ] There is no slow or external work inside a transaction (HTTP, LLM, email, `Task.await`, `GenServer.call` to slow processes). It holds a pool connection and every lock for the whole call. Do the external call first, then write. Or write an intent row and finish the work in an Oban job.
- [ ] Transactions are short, with plain logic. Branch-heavy business logic inside `Repo.transaction` is a smell.
- [ ] PubSub broadcasts and job side effects happen **after** commit (or the job is inserted in the same Multi with `Oban.insert/3`), so subscribers never see uncommitted or rolled-back state.
- [ ] `Repo.transaction` return values are matched: `{:error, failed_op, value, changes}` for a Multi, and `Repo.rollback/1` is used deliberately.

### Locking and races

- [ ] Rows are locked in a **consistent order** everywhere (`order_by: :id` + `lock: "FOR UPDATE"`). Two paths with different orders can deadlock (Postgres 40P01).
- [ ] Lock scope is minimal. Queue-like tables use `FOR UPDATE SKIP LOCKED`. Use `FOR NO KEY UPDATE` when FK inserts would otherwise block. Don't take table locks unless needed.
- [ ] Check-then-insert or check-then-update races are replaced with unique constraints + `on_conflict` (upsert) + `unique_constraint/3`, or with a conditional `update_all` that checks the row count.
- [ ] Counters and balances use `update_all(inc: [...])`, not load–modify–save.
- [ ] Advisory locks (`pg_advisory_xact_lock`) are keyed consistently and released by the transaction.
- [ ] Deadlock (40P01) and serialization failures (40001) are retried where it is safe, with a cap. The isolation level is chosen deliberately if it is raised.
- [ ] Bulk `update_all`/`delete_all` on large hot tables run in batches (by ID range), not in one statement.
- [ ] Pool: `pool_size` ≥ the sum of Oban queue concurrency + expected web concurrency + headroom. Long transactions show up as Ecto `queue_time`, not `query_time`.

### Migrations

- [ ] Indexes on existing tables: `create index(..., concurrently: true)` with `@disable_ddl_transaction true` and `@disable_migration_lock true`.
- [ ] FKs and check constraints on existing tables: add with `validate: false`, then `execute "ALTER TABLE ... VALIDATE CONSTRAINT ..."` in a separate migration.
- [ ] NOT NULL on a big table: add a `CHECK (col IS NOT NULL) NOT VALID` constraint, validate it, then set NOT NULL. Backfills are batched, outside the schema migration (a separate task or migration, with throttling).
- [ ] No column renames, type changes or table renames on hot tables without expand/contract. Before a column is removed, the field is first removed from the Ecto schema and deployed.
- [ ] `add :col, :type, default: <volatile>` (e.g. `fragment("now()")`) rewrites the table on large tables. Constant defaults are fine on PG11+.
- [ ] `lock_timeout` and `statement_timeout` are set for migrations in production, so a blocked migration fails fast instead of queueing every query behind it.
- [ ] Migrations don't call application schemas or contexts (those drift). Use plain SQL or `Ecto.Query` with table names.
- [ ] `down` is reversible or explicitly irreversible.

### Tests

- [ ] The Ecto SQL sandbox runs a test on one connection, so it **hides lock bugs and races**. A race fix needs a test with concurrent processes (sandbox shared mode or an unsandboxed test) or production evidence (deadlock logs, `pg_locks`).

## Sweep (cheap pass over all files)

`Repo.transaction`/`Multi` blocks that contain `Req.`, `Tesla`, `HTTPoison`, `Finch`, LLM clients, `Task.await` or `GenServer.call`. `lock:` without `order_by`. `Repo.get` + `Repo.update` on numeric fields. Migrations with `create index` but no `concurrently`, `references` without `validate: false` on existing tables, `modify` type changes, `rename`, `remove`.
