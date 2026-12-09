# Tooling to recommend

## `quality.ci` alias (mix.exs)

```elixir
defp aliases do
  [
    "quality.ci": [
      "format --check-formatted",
      "compile --warnings-as-errors --force",
      "deps.unlock --check-unused",
      "hex.audit",
      "deps.audit",
      "credo --strict",
      "sobelow --exit",
      "excellent_migrations.check_safety",
      "xref graph --format cycles --label compile-connected --fail-above 0",
      "dialyzer"
    ]
  ]
end
```

Run tests separately in CI (`mix coveralls.github` or `mix test --warnings-as-errors --cover`), because they need a DB service. Alternative: `ex_check` (`mix check`) runs most of these, configured in `.check.exs`.

Deps to add, when missing (`only: [:dev, :test], runtime: false`): `credo`, `dialyxir`, `sobelow`, `mix_audit`, `excellent_migrations`, `excoveralls`, and optionally `boundary`, `styler`, `ex_check`.

Flag versions before you paste them into a client's CI: confirm that `--fail-above` and the sobelow `--exit` threshold behave as expected on their Elixir and Sobelow versions.

## GitHub Actions sketch

```yaml
name: CI
on: [pull_request, push]
jobs:
  quality:
    runs-on: ubuntu-latest
    services:
      postgres:
        image: postgres:16
        env: { POSTGRES_PASSWORD: postgres }
        ports: ["5432:5432"]
        options: --health-cmd pg_isready --health-interval 5s --health-retries 10
    env: { MIX_ENV: test }
    steps:
      - uses: actions/checkout@v4
      - uses: erlef/setup-beam@v1
        with: { version-file: .tool-versions, version-type: strict }
      - uses: actions/cache@v4
        with:
          path: |
            deps
            _build
            priv/plts
          key: mix-${{ runner.os }}-${{ hashFiles('mix.lock', '.tool-versions') }}
      - run: mix deps.get
      - run: mix quality.ci
      - run: mix test --warnings-as-errors --cover
```

Dialyzer needs `plt_local_path: "priv/plts"` (or similar) in the dialyxir config so the PLT can be cached. Many teams move it to its own job.

## Findings about tooling itself (audit)

- A tool is missing from deps or CI → P2. Sobelow or deps.audit missing on a Phoenix app → P1.
- CI runs fewer checks than the alias, or allows failures (`continue-on-error`) → P2.
- `.credo.exs` disables whole categories, the dialyzer ignore file has more than ~20 entries, or `.sobelow-skips` hides real findings → P2. Re-triage them.
- No migration safety check on a project with large tables → P2.
- Coverage: report coverage of risky modules (billing, auth, workers), not the global number.
