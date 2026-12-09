# AI: dev-tool configuration, AI features, cost

This covers two areas: (1) AI coding-tool configuration committed to the repo, and (2) LLM and agent features inside the product. References: the OWASP AI Agent Security Cheat Sheet, the OWASP MCP Security Cheat Sheet, and the OWASP Secure Agent Playbook "Agent Security Audit" play.

## How to hunt

- Dev config files: `CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `.claude/` (settings.json, agents, commands, skills, hooks), `.agents/skills/`, `.codex/` (config.toml), `.gemini/` (settings.json), `.kimi-code/`, `.mcp.json`, `.cursor/`, `.cursorrules`, `.github/copilot-instructions.md`, `.windsurfrules`, `.aider*`.
- Several tools often share one repo. Check that their instruction files agree (e.g. `AGENTS.md` and `CLAUDE.md` don't give conflicting commands), and that each tool's permission and sandbox settings are equally strict (Codex `sandbox_mode`/`approval_policy`, Claude `permissions`, Gemini/Antigravity settings).
- Product call sites: `Anthropic`, `OpenAI`, `LangChain`, `Instructor`/`InstructorLite`, `ReqLLM`, `Bumblebee`/`Nx.Serving`, raw `Req.post` to `api.anthropic.com` / `api.openai.com` / OpenRouter, agent runners that start containers or CLIs.
- For each call site: who or what triggers it, how often, the max cost per run, and what untrusted text reaches the prompt.

## Checklist: dev-tool config in the repo

- [ ] Instructions are accurate: commands, paths and conventions match the code (e.g. `mix precommit` exists, test commands work). They don't contradict each other or the linters. Stale instructions produce wrong code at scale.
- [ ] Permissions: no blanket `Bash(*)`, Codex `danger-full-access` / `approval_policy = "never"`, Gemini/Antigravity YOLO mode, or auto-approve for `rm`, `git push`, deploys, `mix ecto.reset`/`ecto.drop`, or production DB or cloud CLIs. No `--dangerously-skip-permissions` in scripts.
- [ ] Hooks are reviewed like code. They run arbitrary shell commands on every developer machine.
- [ ] MCP servers: each one is justified, its version or source is pinned, there are no secrets in committed config (use env references), and servers with production reach (DB, cloud, payments) are read-only or absent. Tidewave and similar runtime MCPs are dev-only.
- [ ] Agent-written code goes through the same gate as human code (format, compile with warnings as errors, credo, tests), via hooks or CI.

## Checklist: AI features in the product

### Cost (this is where the $63 bug lived)

- [ ] Layered caps: max iterations/steps per run, a wall-clock timeout, a per-run token or $ cap, a per-entity and per-day budget, and bounded retries on 429/5xx.
- [ ] Alerts around 80% of budget, plus a hard spend limit on the provider console as a backstop.
- [ ] Cost is recorded per run, user, task and tenant (input/output/cache tokens × price), and it is visible on a dashboard.
- [ ] Every automatic trigger of a model call passes the loop questions in `money-loops.md` (fires / stops / costs).
- [ ] Context growth: conversation or PR history isn't resent unboundedly. Cost per run doesn't climb with history (the $63 run went from $0.12 to $0.45 per pass). Prompt caching is used where the prefix is stable.
- [ ] User-triggered model calls are rate-limited and quota'd per user and plan.

### Safety and security

- [ ] Prompt injection: user content, retrieved documents, web pages, PR comments and tool outputs are untrusted. They are clearly delimited, and they can't widen tool permissions.
- [ ] Least privilege for tools. Destructive or external-effect tools (send email, pay, merge, delete) require human approval or are absent. Unknown tools or missing approval config fail closed.
- [ ] Authorization is enforced by the tool or server code, never by the model ("the model said the user is an admin" is not authorization).
- [ ] SSRF and data exfiltration through model-generated URLs and tool parameters (allowlists, no internal hosts).
- [ ] Output handling: model output is parsed defensively (JSON schema / structured outputs). Malformed output leads to a bounded retry, then an error state, never a re-dispatch loop. Model output is never `raw/1`-rendered or `eval`'d.
- [ ] Logged prompts and outputs are scrubbed of PII and secrets, with retention defined. Provider data-retention settings fit the data.
- [ ] API keys live in runtime config, are scoped per environment, and are never sent to the browser.

### Robustness

- [ ] Model IDs and parameters are in config, not scattered literals. There is a fallback for deprecated or unavailable models and for refusals.
- [ ] Timeouts on model calls. Long runs go to Oban or a supervised task, not the request path. Streaming is used where the response is long.
- [ ] Evals or golden tests exist for prompts that drive business decisions, and they run when prompts or models change.

## Sweep (cheap pass over all files)

Model name literals (`claude-`, `gpt-`, `o1`, `gemini`). HTTP calls to LLM hosts without a `receive_timeout`. LLM calls inside `Repo.transaction` or inside loops. Workers that call an LLM and have no `max_attempts`/`unique`. `raw(` on assigns that hold model output.
