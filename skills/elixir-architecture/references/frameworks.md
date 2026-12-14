# Frameworks and outside dependencies (report sections 1 and 2)

Input: `stack.md` (from `scripts/stack.sh`), `mix.exs`, `mix.lock`, `config/*.exs`, `application.ex`.

## 1. Architecture-level Elixir dependencies

List only the deps that shape the architecture, grouped by role. The dev and test tools go in one
line at the end.

| Role | What to name |
|---|---|
| Web | Phoenix (version, LiveView?, channels?), Bandit/Cowboy, Absinthe, JSON:API, OpenAPI |
| Domain | Ash (+ extensions), Commanded, Reactor, plain contexts. Say which one carries the business logic |
| Data | Ecto adapters, Ash data layers, extra stores (ClickHouse, Redis, Mnesia, ETS caches, S3) |
| Jobs | Oban (OSS/Pro/Web), AshOban, Quantum, Broadway, GenStage |
| Auth | AshAuthentication, phx.gen.auth, Guardian, Pow, Ueberauth |
| Integration | HTTP clients, mailers, cloud SDKs, payment SDKs, message brokers |
| Observability | Telemetry, OpenTelemetry, error trackers, metrics exporters |
| AI | LLM clients, Nx/Bumblebee, MCP servers, dev-time agent tooling |
| Cluster | libcluster, DNSCluster, Horde, distributed registries |
| Native | Rustler/Zig NIFs, ports, MuonTrap |

For each, give the locked version and how far behind the latest it is (`mix hex.outdated`, if it runs
without network errors).

**Look for:**

- Two tools for one job: two HTTP clients, two job systems (Oban + Quantum), Ash resources and hand
  Ecto contexts over the same tables, two caches.
- Git dependencies, forks and `override: true`. Each one is a maintenance debt: is it pinned to a
  ref, and is there a note on why and when it can go back to Hex?
- Pre-release versions (`-rc`) in production paths.
- Libraries whose major version is two or more behind (Phoenix < 1.7, LiveView < 1.0, Oban < 2.17,
  Ash < 3).
- Deps marked `runtime: false` or `only: :dev` that are still referenced from `lib/` (compile error in
  prod releases).
- Old-style Elixir/OTP pins in `.tool-versions` or `mise.toml` that differ from CI and the Dockerfile.

## 2. Non-Elixir dependencies

Build one table:

| Service | Kind | How the app reaches it | Config (env var) | Used for | Required at boot? |
|---|---|---|---|---|---|

Kinds: database, cache, search, object storage, queue/broker, scheduler, external API, email/SMS,
auth provider, observability, OS binary, JS/asset runtime, deployment platform.

Sources, all in `stack.md`: repos and adapters, compose services, Dockerfile packages, env vars,
outbound hosts, files calling HTTP clients, `System.cmd`/ports, CI services and deploy files. Open the
client modules to name what each API is used for.

**Cron and schedulers:** list every place time triggers work: Oban Cron, AshOban schedulers,
`Process.send_after` loops, Quantum, k8s CronJobs, GitHub Actions `schedule:`. Note which run in every
node of a cluster (a `send_after` loop does, Oban Cron does not).

**Look for:**

- An external API with no timeout, retry policy or circuit breaker (`receive_timeout`, `retry:` in
  Req, Oban `max_attempts` and backoff).
- Secrets read in `config/config.exs` or `prod.exs` at compile time instead of `runtime.exs`.
- Env vars read with `System.get_env/1` and a silent default where `fetch_env!/1` should fail at boot.
- Services in compose that prod doesn't have (or the reverse), and services CI doesn't start.
- A service that's required at boot (repo in the supervision tree) but unreachable in some
  environment, or a non-critical one (analytics, CMS) that can take the whole app down at startup.
- OS binaries called through `System.cmd` with no check that they exist in the release image.
- Webhooks in: check for signature verification and idempotency (link to the elixir-review skill's
  security checklist if it's installed).
