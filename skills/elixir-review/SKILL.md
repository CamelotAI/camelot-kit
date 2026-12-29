---
name: elixir-review
description: Review Elixir code (Phoenix, Ecto, LiveView, Oban, Ash, Absinthe) in two modes. `pr` reviews a PR, branch or diff and returns a verdict. `audit` reviews a whole repo and writes a ranked report. Findings are ranked money loss > security > performance > DB locking > maintainability > docs, plus AI tool config and cost. With `--fix`, `pr` mode also fixes confirmed P0/P1 findings in a bounded fix-and-re-review loop. Use when asked to review an Elixir PR or diff, or to audit an Elixir codebase.
compatibility: Needs bash, git and mix; gh and psql are optional. Works in any Agent Skills harness (Claude Code, Codex, Gemini CLI, Antigravity, Kimi Code).
---

# Elixir review

Two modes, one checklist. Part of [CamelotKit](../../README.md).

- `pr [PR#|base]`: is this diff safe to merge? Produces a verdict and findings.
- `audit [path]`: where will this system hurt, and in what order do we fix it? Produces a report.

Options: `--depth quick|standard|deep`, `--comment` (post PR comments, after confirmation), `--fix` (`pr` mode only: fix confirmed P0/P1 findings in a loop, after confirmation; see step 8), `--max-rounds N` (fix loop rounds, default 3). How you invoke the skill differs by tool; see `README.md`.

`<skill-dir>` below means the directory that contains this `SKILL.md`, usually `~/.agents/skills/elixir-review/`. Skill files:

| Path | Use |
|---|---|
| `scripts/quality.sh` | Tool gate (format, compile, credo, sobelow, audits, dialyzer, tests) with a summary table |
| `scripts/risk-grep.sh` | Risk flags in a diff (`--diff BASE`) or the whole repo (`--repo`) |
| `scripts/inventory.sh` | System map for an audit (versions, contexts, Oban, GenServers, HTTP/LLM call sites, AI config) |
| `scripts/prod-evidence.sql` | Read-only Postgres and Oban evidence queries (slow queries, locks, deadlocks, job loops) |
| `references/money-loops.md` | Specialist checklist: money-loss bugs, loops, triggers, idempotency |
| `references/security.md` | Specialist checklist: authorization, injection, secrets, Absinthe, Ash |
| `references/db-locking.md` | Specialist checklist: transactions, locks, deadlocks, migrations |
| `references/performance.md` | Specialist checklist: N+1, unbounded queries, LiveView, processes |
| `references/maintainability-docs.md` | Specialist checklist: structure, tests, docs |
| `references/ai.md` | Specialist checklist: AI dev-tool config and AI features in the product |
| `references/report-template.md` | Finding format, severities, verdicts, PR and audit report layouts |
| `references/tooling.md` | `quality.ci` alias and CI workflow to recommend to the client |

Run scripts from the target repo root, e.g. `bash <skill-dir>/scripts/risk-grep.sh --diff origin/main`.

## Ground rules

1. **Read-only by default.** Never edit the code under review, never push, never post to GitHub, unless the user passed `--comment` or `--fix`, or asked. Without `--fix`, never auto-fix: findings are findings. With `--fix`, edit only the working tree of the reviewed branch, as step 8 says. Never commit or push fixes unless the user asks.
2. **Production is off-limits by default.** Run `prod-evidence.sql` only when the user gives a read-only connection (a replica or read-only role) and confirms. Otherwise, hand them the file to run and ask them to paste the output.
3. **Every finding needs a concrete failure scenario.** "With inputs X in state Y, Z happens, costing W." No scenario, no finding. Don't report style issues that a tool (format, credo) already enforces.
4. **Mark pre-existing issues.** In `pr` mode, issues in code the diff didn't touch are labelled `pre-existing` and never block the verdict.
5. **Workspace:** write all artifacts to `.review/<YYYY-MM-DD>-<slug>/` in the repo root. Add `.review/` to `.git/info/exclude` (local only, never commit it).
6. **Cost guard for the review itself.** The review must not become its own $63 loop:
   - `pr`: at most 5 subagents. Under ~150 changed lines with ≤ 2 risk categories: review inline with no subagents.
   - `audit`: show the agent plan (count × role) and ask once before spawning more than 8 agents.
   - Never respawn an agent for the same scope. If one fails, do that scope inline.
7. **Asking the user:** use your tool's question UI if it has one. Otherwise ask in chat and wait.

## Roles, models and subagents

The work is described by **role**. Map each role to what your tool offers:

| Role | Used for | Claude Code (Agent tool `model` / `effort`) | Other tools |
|---|---|---|---|
| `fast` | Inventory, grep-and-classify, file summaries | `haiku` / default | Smallest or fastest model, low reasoning |
| `standard` | Broad checklist sweeps (audit), performance specialist | `sonnet` / `medium` (`high` for performance) | Default model, medium reasoning |
| `strong` | Specialists (money-loops, security, db-locking, ai) and the verifier | `opus` / `high` | Strongest model, high reasoning |
| `strongest` | `--depth deep` verifier for P0s in an audit | `fable` / `high` | Strongest model at maximum reasoning |

Notes for each tool (check the exact model names in your tool):

- **Claude Code:** use the Agent tool with `subagent_type: general-purpose` and the model and effort above.
- **Codex:** use subagents if your version has them, and pick the model and reasoning effort per role. If it doesn't, use sequential mode.
- **Gemini CLI and Antigravity:** Flash for `fast`/`standard`, Pro for `strong`/`strongest`. `agy --effort` sets reasoning effort. Antigravity can run several agents at once.
- **Kimi Code:** usually one model for every role. Keep thinking on for `strong` work and rely on the verify step.

**Sequential mode** is for tools without subagents, or when the user asks for a single agent. Run the specialists one at a time yourself. For each one: read only its reference file, review, then append findings to `.review/<dir>/findings-<name>.md` in the finding format. Before moving to the next specialist, drop the details and keep only the findings file. The verify step then re-reads the code for each P0/P1.

Tell every subagent it is read-only. This holds with `--fix` too: only you edit files, so fixes never conflict.

## Mode `pr`

### 1. Resolve the target

- PR number and `gh` available: run `gh pr view N --json title,body,baseRefName,headRefName,additions,deletions,files,url` and `gh pr diff N > .review/.../diff.patch`. If the branch is not checked out, read files with `gh pr diff` and `git show`, or ask before checking it out.
- Otherwise: base = the argument, or `origin/main` / `main`. Run `git diff --no-ext-diff --no-color $(git merge-base BASE HEAD)...HEAD > .review/.../diff.patch` (always pass `--no-ext-diff`; difftastic or other external diff tools may be configured). Include uncommitted changes when the user says "my changes".
- Read the PR description and linked issue. Write down the intended behaviour in one sentence. You review against intent, not only against the code.
- Size: if the diff has more than ~400 changed lines of logic, say so and recommend a split. Still review, in risk order.

### 2. Gate (priority 0)

- If `gh` is available: run `gh pr checks N`. Green: record it and move on.
- Otherwise: run `scripts/quality.sh --fast` (no dialyzer or tests). Run the full script if the user asks.
- Gate failures are listed first in the report. If format, compile or credo fail: verdict **BLOCKED (gate)**. Stop, unless the user asks to continue anyway.

### 3. Risk triage

Run `scripts/risk-grep.sh --diff BASE`. Note which categories fired: `money`, `loops`, `transactions`, `migrations`, `external`, `security`, `liveview`, `graphql`, `ash`, `ai`, `config`.

### 4. Specialists

Pick specialists from the flags:

| Flags fired | Specialist | Reference |
|---|---|---|
| `money`, `loops`, or any Oban worker, cron or trigger | money-loops | `money-loops.md` |
| `security`, `liveview`, `graphql`, `ash`, `config`, router or auth files | security | `security.md` |
| `transactions`, `migrations` | db-locking | `db-locking.md` |
| `external`, `liveview`, new queries in loops | performance | `performance.md` |
| `ai`, or AI config files changed (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `.claude/`, `.agents/`, `.codex/`, `.gemini/`, `.kimi-code/`, `.mcp.json`) | ai | `ai.md` |
| always (inline, by you) | correctness + maintainability | `maintainability-docs.md` |

Run the chosen specialists in parallel as subagents if your tool supports that, otherwise in sequential mode. Use this prompt template:

```
You are the <NAME> specialist reviewing an Elixir PR. READ-ONLY: do not edit files, run migrations, or push.
Repo: <abs path>. Diff: <abs path to diff.patch>. Base: <base>. Intent: <one sentence>.
Risk lines for your area: <paste the matching risk-grep section>.
Checklist: read <skill-dir>/references/<ref>.md and apply it to the diff.
Read the surrounding code (callers, schemas, workers, config) as needed. Do not limit yourself to the hunk.
Report ONLY real issues, each in this exact format:
- severity: P0|P1|P2|P3
  location: path:line
  title: <≤ 12 words>
  scenario: <concrete inputs/state → wrong outcome, and its cost>
  fix: <smallest change that removes the risk>
  confidence: high|medium|low
  pre_existing: true|false
If you find nothing, say "No findings" and list what you checked. No style nits that format or credo enforce.
```

While they run, do the inline correctness pass yourself, reading in risk order: migrations → schemas/changesets → contexts/transactions → workers/schedulers → web layer → config → tests.

### 5. Loop questions (always, by you)

For every loop, poller, retry, Oban job, cron, AshOban trigger or `send_after` that the diff adds or changes, write down:

- **Fires when:** …
- **Stops when:** … (Is the stop condition durable, in the DB? Is it reachable? Is it never reset inside the branch it guards?)
- **One pass costs:** … (DB, API, LLM tokens, $)

A stop condition that is missing, only in memory, or resettable is a P0.

### 6. Verify

Merge and dedupe the findings. For each P0/P1, run one `strong` verifier, or do it inline if there are 3 or fewer. The verifier tries to **refute** each finding by reading the actual code: is the path reachable, is it guarded elsewhere, does a constraint or test already cover it? Label each finding CONFIRMED, PLAUSIBLE or REFUTED. Drop REFUTED findings. Keep PLAUSIBLE ones, marked as such.

### 7. Verdict and output

Write `.review/.../review.md` using the PR layout in `references/report-template.md`. Give the verdict:

- **BLOCKED**: any confirmed P0, or a failing gate.
- **REQUIRES CHANGES**: any confirmed P1.
- **PASS WITH WARNINGS**: only P2/P3 or plausible findings.
- **PASS**: nothing material.

In chat: the verdict, the P0/P1 list with `path:line`, the loop answers, and the report path. With `--fix`, go on to step 8 before posting anything. With `--comment`: post inline comments for P0–P2 with `gh` only after showing the list and getting a yes. After a fix loop, comment only on the findings that are still open.

### 8. Fix loop (`--fix` only)

**Preconditions.** Stop and ask if one fails:

- The reviewed branch is checked out locally. If it is not (for example, a PR you read with `gh pr diff`), ask before checking it out.
- The working tree is clean (`git status --porcelain` is empty), so your fixes don't mix with the user's own edits. Record the start commit: `git rev-parse HEAD`.
- The gate ran. Compile errors are fixed first, like findings. Format failures are fixed with `mix format` on the changed files only.

**Scope.** Fix only CONFIRMED P0/P1 findings with `pre_existing: false`. List the rest (PLAUSIBLE, P2/P3, pre-existing) as not fixed, unless the user names them. Don't fix a finding, and mark it `needs decision`, when the fix needs any of these:

- a product or API decision, a changed public interface, or a data backfill;
- a migration on a table that may be large or hot (see `db-locking.md`);
- changes to config, secrets, CI or deploy files;
- deleting or weakening a test.

**Confirm once.** Show the fix plan: each finding, its `path:line` and the change you will make. Get a yes before you edit anything.

**Each round** (at most `--max-rounds`, default 3):

1. **Fix.** Apply one finding at a time, yourself. Make the smallest change that removes the scenario, as the finding's `fix` field says. Where it's practical, add or extend a test that reproduces the scenario and fails without the fix. Never change an existing assertion to make it pass.
2. **Check.** Run `scripts/quality.sh --fast`, then `mix test` for the test files of the touched modules and any test you added. Run `scripts/risk-grep.sh --diff BASE` again.
3. **Re-review the fixes.** Review only the round's own diff (`git diff --no-ext-diff <round start>`):
   - For each finding you fixed, try to refute "fixed": does the scenario still happen on another path? Label it FIXED or STILL OPEN.
   - Check whether the fix added new issues. Run the specialist for each risk category the fix touched. Do it inline when the round's diff is under ~150 lines, otherwise use at most 2 subagents in a round. Never respawn a subagent for the same scope. New issues go through the verify step (step 6) like any other finding.
4. **Log.** Append the round to `.review/.../fix-log.md`: the findings fixed, the files touched, the check results, the new findings, and what is still open.

**Stop** when the first of these happens:

- No CONFIRMED P0/P1 is open and the gate is green: done.
- `--max-rounds` rounds have run.
- No progress: a round ends with the same open P0/P1 set as the round before.
- A fix turns out to need a decision from the list above. Stop work on that finding, mark it `needs decision`, and continue with the others.
- A check fails and you can't tell whether your fix caused it. Stop and report it. Don't guess.

**Output.** Update `review.md` with the "Fix loop" section from `references/report-template.md`, and give a new verdict for the working tree. In chat: the verdict before and after, the fixed findings, the ones still open or marked `needs decision`, `git diff --no-ext-diff --stat <start commit>`, and a note that nothing was committed. Ask whether to commit; if the user says yes, commit only the files you changed.

## Mode `audit`

`--fix` does not apply to `audit`. If the user passes it, say so, and offer to run `pr --fix` on a branch for the P0s after the report.

### Phase 0: Scope

Ask once, unless the user already said:

- Where does money move? (payments, credits, paid APIs, LLM tokens, SMS/email)
- Is production evidence available (a read-only DB URL, Oban dashboard, error tracker, LLM billing), or will they run SQL themselves?
- Depth: `quick` (tools + inventory + risk sweeps, ~1 h), `standard` (default), or `deep` (`strongest` verifier, all flagged files read).

If they don't know, infer from the code and list the assumptions in the report.

### Phase 1: Tool baseline

Run `scripts/quality.sh` (full) and save its output to `.review/.../baseline.md`. Do not fix anything. Skipped or disabled checks are findings (see `references/tooling.md`).

### Phase 2: Map

Run `scripts/inventory.sh > .review/.../inventory.md`. Read it. List the contexts or Ash domains, Oban queues and cron, GenServers, external integrations, LLM call sites, and AI dev-tool config. If the app compiles, also run `mix phx.routes` and `mix xref graph --format stats`. Mark each route as public, authenticated or admin.

### Phase 3: Sweeps

1. Run `scripts/risk-grep.sh --repo --all > .review/.../risk.txt`.
2. **Specialists** (`strong`): money-loops, security, db-locking and ai, each given the risk lines for its area plus the relevant inventory sections. Run performance as `standard`. Each one uses the same prompt template as in `pr` mode, with "Diff" replaced by "Scope: whole repo, start from these flagged files".
3. **Sweeps** (`standard`): split `lib/` by context or top-level directory into ≤ 6 chunks. Each sweep agent applies the **Sweep** items of every reference file to its chunk.
4. Show the plan before spawning if it adds up to more than 8 agents.

### Phase 4: Production evidence

- If the user gave a read-only connection and confirmed: `psql "$URL" -X -f <skill-dir>/scripts/prod-evidence.sql > .review/.../prod-evidence.txt`.
- Otherwise: give them the path to the file and ask them to paste the output.

Map the top queries, lock waits, deadlocks and Oban anomalies (especially jobs re-inserted many times a day per entity, which is the loop signal) back to code. Production evidence can promote or demote a finding.

### Phase 5: Verify and report

Verify all P0/P1 findings as in `pr` mode (`strongest` for P0s when `--depth deep`). Write `.review/.../audit-report.md` using the audit layout in `references/report-template.md`: executive summary in business terms, tool baseline, findings table, fix plan (P0 this week → quick wins → structural work), and recommended CI changes from `references/tooling.md`.

In chat: the top 3 risks, the P0 count, and the report path.
