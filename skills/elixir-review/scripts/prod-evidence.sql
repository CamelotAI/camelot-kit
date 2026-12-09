-- Production evidence for an Elixir/Ecto/Oban review. READ-ONLY.
-- Run against a read replica or with a read-only role:
--   psql "$READONLY_DATABASE_URL" -X -f prod-evidence.sql > prod-evidence.txt
-- Each query is independent; failures (missing extension, missing oban_jobs, permissions) are skipped.
-- If Oban uses a prefix, set it first:  psql ... -v oban_schema=myprefix  (default: public)

\set ON_ERROR_STOP off
\pset pager off
\pset null '∅'
\if :{?oban_schema}
\else
  \set oban_schema public
\endif

SET default_transaction_read_only = on;
SET statement_timeout = '30s';
SET lock_timeout = '1s';

\echo '=== 0. Server ==='
SELECT version(), current_database(), now();

\echo '=== 1. Top 20 queries by total time (pg_stat_statements, PG13+) ==='
SELECT round(total_exec_time::numeric/1000, 1) AS total_s,
       calls,
       round(mean_exec_time::numeric, 2) AS mean_ms,
       round(max_exec_time::numeric, 2) AS max_ms,
       rows,
       left(regexp_replace(query, '\s+', ' ', 'g'), 220) AS query
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 20;

\echo '=== 2. Top 15 queries by mean time (calls > 50) ==='
SELECT round(mean_exec_time::numeric, 2) AS mean_ms, calls,
       left(regexp_replace(query, '\s+', ' ', 'g'), 220) AS query
FROM pg_stat_statements
WHERE calls > 50
ORDER BY mean_exec_time DESC
LIMIT 15;

\echo '=== 3. Deadlocks, conflicts, temp files since stats reset ==='
SELECT datname, deadlocks, conflicts, temp_files, pg_size_pretty(temp_bytes) AS temp_bytes,
       xact_commit, xact_rollback, stats_reset
FROM pg_stat_database
WHERE datname = current_database();

\echo '=== 4. Long-running and idle-in-transaction sessions (> 30 s) ==='
SELECT pid, usename, application_name, state,
       now() - xact_start AS xact_age, now() - query_start AS query_age,
       wait_event_type, wait_event,
       left(regexp_replace(query, '\s+', ' ', 'g'), 160) AS query
FROM pg_stat_activity
WHERE datname = current_database()
  AND state <> 'idle'
  AND (now() - coalesce(xact_start, query_start)) > interval '30 seconds'
ORDER BY xact_age DESC NULLS LAST
LIMIT 20;

\echo '=== 5. Current lock waits (who blocks whom) ==='
SELECT blocked.pid AS blocked_pid,
       left(regexp_replace(blocked.query, '\s+', ' ', 'g'), 120) AS blocked_query,
       blocking.pid AS blocking_pid,
       left(regexp_replace(blocking.query, '\s+', ' ', 'g'), 120) AS blocking_query,
       now() - blocked.query_start AS waiting
FROM pg_stat_activity blocked
JOIN LATERAL unnest(pg_blocking_pids(blocked.pid)) AS b(pid) ON true
JOIN pg_stat_activity blocking ON blocking.pid = b.pid
WHERE blocked.datname = current_database();

\echo '=== 6. Connections by state and application ==='
SELECT application_name, state, count(*)
FROM pg_stat_activity
WHERE datname = current_database()
GROUP BY 1, 2 ORDER BY 3 DESC;

\echo '=== 7. Largest tables, scan pattern ==='
SELECT relname,
       pg_size_pretty(pg_total_relation_size(relid)) AS total_size,
       n_live_tup, n_dead_tup,
       seq_scan, seq_tup_read, idx_scan,
       CASE WHEN seq_scan + coalesce(idx_scan,0) > 0
            THEN round(100.0 * seq_scan / (seq_scan + coalesce(idx_scan,0)), 1) END AS seq_pct,
       last_autovacuum, last_autoanalyze
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC
LIMIT 20;

\echo '=== 8. Foreign keys without a supporting index ==='
SELECT c.conrelid::regclass AS table_name,
       string_agg(a.attname, ', ' ORDER BY x.n) AS fk_columns,
       c.conname
FROM pg_constraint c
CROSS JOIN LATERAL unnest(c.conkey) WITH ORDINALITY AS x(attnum, n)
JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = x.attnum
WHERE c.contype = 'f'
  AND NOT EXISTS (
    SELECT 1 FROM pg_index i
    WHERE i.indrelid = c.conrelid
      AND (i.indkey::int2[])[0:cardinality(c.conkey)-1] @> c.conkey::int2[]
  )
GROUP BY c.conrelid, c.conname
ORDER BY 1;

\echo '=== 9. Unused indexes (idx_scan = 0, > 1 MB, not unique/PK) ==='
SELECT s.relname AS table_name, s.indexrelname AS index_name,
       pg_size_pretty(pg_relation_size(s.indexrelid)) AS size
FROM pg_stat_user_indexes s
JOIN pg_index i ON i.indexrelid = s.indexrelid
WHERE s.idx_scan = 0 AND NOT i.indisunique AND NOT i.indisprimary
  AND pg_relation_size(s.indexrelid) > 1024*1024
ORDER BY pg_relation_size(s.indexrelid) DESC
LIMIT 20;

\echo '=== 10. Oban: jobs by queue and state ==='
SELECT queue, state, count(*)
FROM :"oban_schema".oban_jobs
GROUP BY 1, 2 ORDER BY 1, 2;

\echo '=== 11. Oban: inserts per worker, last 24 h (loop signal: high counts on expensive workers) ==='
SELECT worker, count(*) AS inserted_24h,
       count(DISTINCT args) AS distinct_args,
       round(count(*)::numeric / greatest(count(DISTINCT args), 1), 1) AS jobs_per_distinct_args
FROM :"oban_schema".oban_jobs
WHERE inserted_at > now() - interval '24 hours'
GROUP BY worker
ORDER BY inserted_24h DESC
LIMIT 25;

\echo '=== 12. Oban: same worker+args inserted > 10 times in 24 h (likely re-dispatch loops) ==='
SELECT worker, left(args::text, 160) AS args, count(*) AS times,
       min(inserted_at) AS first, max(inserted_at) AS last
FROM :"oban_schema".oban_jobs
WHERE inserted_at > now() - interval '24 hours'
GROUP BY worker, args
HAVING count(*) > 10
ORDER BY times DESC
LIMIT 25;

\echo '=== 13. Oban: retryable/discarded by worker, last 7 days, with last error ==='
SELECT worker, state, count(*) AS jobs, max(attempt) AS max_attempt,
       left((array_agg(errors[array_length(errors,1)] ORDER BY attempted_at DESC))[1]::text, 200) AS last_error
FROM :"oban_schema".oban_jobs
WHERE state IN ('retryable', 'discarded')
  AND inserted_at > now() - interval '7 days'
GROUP BY worker, state
ORDER BY jobs DESC
LIMIT 25;

\echo '=== 14. Oban: queue latency (available jobs waiting longer than 1 min) ==='
SELECT queue, count(*) AS waiting, max(now() - scheduled_at) AS max_wait
FROM :"oban_schema".oban_jobs
WHERE state = 'available' AND scheduled_at < now() - interval '1 minute'
GROUP BY queue ORDER BY max_wait DESC;

\echo '=== 15. Oban table size (pruner working?) ==='
SELECT pg_size_pretty(pg_total_relation_size(format('%I.oban_jobs', :'oban_schema')::regclass)) AS oban_jobs_size,
       (SELECT count(*) FROM :"oban_schema".oban_jobs) AS rows;
