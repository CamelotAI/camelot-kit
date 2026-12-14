# Data model (report sections 3 and 5)

Input: `schemas.md` and `er-*.mmd` (from `scripts/introspect.exs`), migrations under
`priv/*/migrations`, `priv/resource_snapshots` (Ash), and the DB itself only if the user gave a
read-only connection.

## 3. ER diagram

- Start from `er-overview.mmd` (all stored entities and relationships, no fields). If it has more than
  ~30 entities, show the overview and then one diagram per domain or context from `er-<group>.mmd`.
- Each diagram goes in the report as a fenced ` ```mermaid ` block. Trim fields that add nothing
  (`inserted_at`, `updated_at`) from the per-group diagrams when they get long, and say so.
- One diagram per data store. Postgres and ClickHouse (or any second store) are separate diagrams,
  with a note on how data moves between them.
- Show cross-group relationships: the per-group files list outside entities as `external` stubs.
- If introspection couldn't run, build the diagrams from `schema`/`attributes`/`relationships` blocks
  and migrations by hand, and say so.

## 5. Schema tables

Lead with the summary table from `schemas.md` (module, kind, store, table, field and relationship
counts). Then one table per entity with its fields, types, nullability, keys and relationships. For
projects with more than ~40 entities, keep the full per-entity tables in an appendix file
(`schemas.md`) and put only the summary plus the entities that have findings in the report.

Add a column to the summary for what each resource is protected by: policies (Ash), or "context
functions only" (Ecto).

## What to look for

**Integrity**

- `belongs_to` without a DB foreign key, or with `on_delete` that doesn't match the domain (orphans,
  cascades that delete history). Check the migration's `references(...)`.
- Identities or `unique_constraint` without a matching unique index.
- Nullable columns that the code treats as required (`allow_nil? true` / no `validate_required`).
- Status fields as free `:string` instead of `Ecto.Enum` / `Ash.Type.Atom` with `one_of`, or with
  no DB check constraint.
- Money as `:float`. It must be `:decimal`, integer cents or `Money`.
- Timestamps as `:naive_datetime` in a multi-timezone app.

**Shape**

- God tables: one resource with 30+ attributes or 15+ relationships. Usually several concepts share
  a row; split by lifecycle.
- JSON/map columns that hold structured data the code queries into. They should be an embedded
  schema or their own table.
- Polymorphic `*_type` + `*_id` pairs with no FK.
- Ash resources and hand-written Ecto schemas on the same table: two sources of truth for validation.
- Missing indexes on FK columns and on columns used in `where`/`filter` by jobs and list pages
  (grep the Ash `filter`, `read` preparations and Ecto queries for the column).

**Authorization (Ash)**

- Resources without `Ash.Policy.Authorizer`, or with policies but `authorize?: false` calls in
  `lib/`.
- Private attributes (`public?: false`) that still appear in an action's `accept`.

**Analytics stores (ClickHouse, TimescaleDB, etc.)**

- Engine and ORDER BY matching the read pattern; updates modelled as appends; materialized views
  with a backfill plan.

**Migrations**

- Count and age; squashed or not; generated (Ash codegen) vs hand-written; any data migrations mixed
  into schema migrations; risky operations without `concurrently` on big tables.
