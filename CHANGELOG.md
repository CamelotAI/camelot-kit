# Changelog

## Unreleased

- New skill `frontend-architecture`: frontend report for web apps with a JS UI (stack and bundle, outside scripts, client data model, module graph, LiveView hook and event contracts, client async work), with a dependency-free `inspect.mjs` collector that also reads Phoenix colocated hooks. `elixir-architecture` uses it for a Frontend section.
- New skill `elixir-architecture`: architecture report for Elixir projects (frameworks, outside services, ER and data-flow diagrams, schema and Oban job tables, strengths/weaknesses/recommendations), with `stack.sh`, `introspect.exs` and `flows.sh` collectors.
- Initial repo layout: `skills/`, `rules/`, `prompts/`, and `install.sh` (user links, project copies, `--check`).
- New skill `elixir-review`: PR and whole-repo review for Elixir, Phoenix, Ecto, LiveView, Oban, Ash and Absinthe, with tool gate, risk-grep, inventory and production-evidence scripts.
