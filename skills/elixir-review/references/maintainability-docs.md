# Correctness, maintainability, documentation

Priorities 5 and 6. Also covers general correctness, which the main agent reviews inline in `pr` mode. Skip anything that format or credo already enforce.

## Correctness (inline pass)

- [ ] The code does what the PR intent says. Edge cases: empty lists, `nil`, duplicate input, concurrent calls, time zones.
- [ ] Every `case`/`with`/function head handles all the shapes the callee returns. Typos in atoms (`:eror`) and in map keys (string vs atom keys from params or JSON) are absent.
- [ ] `with` has explicit `else` clauses. No `_ -> :ok` that turns failures into success. Bang functions (`Repo.insert!`) only where a crash is the intended behaviour.
- [ ] Changesets validate what the DB constrains, and declare `unique_constraint`/`foreign_key_constraint`, so constraint errors come back as `{:error, changeset}`, not as crashes.
- [ ] Time: `DateTime.utc_now()` (not `NaiveDateTime.local_now`), and comparisons use `DateTime.compare` / `DateTime.before?`, not `<`/`>` on structs.
- [ ] Tests cover the failure path and the new behaviour. They don't only assert that the happy path returns `:ok`.

## Maintainability

- [ ] Business logic lives in contexts or Ash resources, not in controllers, LiveViews, resolvers or workers. Workers stay thin.
- [ ] Contexts are cohesive. A god context (40+ public functions, several unrelated domains) should be split. No context reaches into another context's schemas or `Repo` queries directly (Boundary can enforce this).
- [ ] No compile-time dependency cycles (`mix xref graph --format cycles --label compile-connected`). Avoid macros and `import` that create compile-time deps across contexts.
- [ ] Third-party APIs are wrapped behind a behaviour module, configured per environment, and mocked with Mox in tests.
- [ ] Function size and nesting stay small. Use pattern matching in heads instead of deep `cond`/`if` chains. Pipelines are readable.
- [ ] Consistent return shapes: `{:ok, value} | {:error, reason}`. No mixing of `nil`, `false` and `{:error, _}` for failure in one API.
- [ ] Typespecs on public context functions. Dialyzer is clean, or its ignore file is small and explained.
- [ ] Tests: `async: true` where possible, no `Process.sleep` for synchronisation, factories or fixtures in one place, no testing of private functions via hacks, no flaky time-dependent assertions.
- [ ] Config: `config/runtime.exs` holds environment-specific values, `Application.compile_env` is used only for compile-time needs, and there are no `Application.get_env` calls scattered at runtime in hot paths.
- [ ] Dead code: unused modules or functions, stale feature flags, commented-out blocks.
- [ ] `.credo.exs` doesn't disable whole categories. The dialyzer ignore file and `.sobelow-skips` are small and justified.

## Documentation

- [ ] `@moduledoc` on every context and public module (`@moduledoc false` only for internals). `@doc` on public functions, with doctests where they are cheap.
- [ ] Comments explain **why**: invariants, lock order, idempotency requirements, "this must stay before X because…". They don't narrate what the code does.
- [ ] The README covers setup, required env vars, how to run tests and quality checks, seeds, and deploy.
- [ ] Runbooks exist for Oban queues and cron, for what to do when a loop or cost alert fires, and for how to retry or discard jobs.
- [ ] Architecture notes or ADRs exist for non-obvious decisions (why Ash, why this lock strategy, why this queue layout).
- [ ] Libraries have a CHANGELOG and a documented public API.

## Sweep (cheap pass over all files)

Modules without `@moduledoc`. Public functions without `@doc` in contexts. Modules over 500 lines or contexts with 40+ public functions. `Repo.` calls in `*_web/` modules. `Process.sleep` in `test/`. `TODO`/`FIXME`/`HACK` count.
