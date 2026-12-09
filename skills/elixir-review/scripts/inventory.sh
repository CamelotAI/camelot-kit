#!/usr/bin/env bash
# System map for an Elixir audit. Read-only, no compilation needed (uses grep).
#   inventory.sh > .review/<dir>/inventory.md
# Compatible with macOS bash 3.2.
set -u
[ -f mix.exs ] || { echo "Run from the project root (no mix.exs here)." >&2; exit 2; }

g() { # grep -rnE over Elixir sources, excluding deps/_build
  grep -rnE --include='*.ex' --include='*.exs' --include='*.heex' "$@" lib apps config priv/repo 2>/dev/null
}
files_with() { grep -rlE --include='*.ex' --include='*.exs' "$1" lib apps 2>/dev/null | sort; }
section() { echo; echo "## $1"; echo; }

echo "# Inventory: $(basename "$(pwd)") — $(date '+%Y-%m-%d')"

section "Size"
echo "- Umbrella: $( [ -d apps ] && echo yes || echo no )"
echo "- .ex files in lib/apps: $(find lib apps -name '*.ex' 2>/dev/null | wc -l | tr -d ' ')"
echo "- Lines of .ex: $(find lib apps -name '*.ex' -print0 2>/dev/null | xargs -0 cat 2>/dev/null | wc -l | tr -d ' ')"
echo "- Test files: $(find test apps -name '*_test.exs' 2>/dev/null | wc -l | tr -d ' ') (async: true in $(grep -rl 'async: true' test apps 2>/dev/null | wc -l | tr -d ' '))"
echo "- Migrations: $(ls priv/repo/migrations 2>/dev/null | wc -l | tr -d ' ') (latest: $(ls priv/repo/migrations 2>/dev/null | tail -1))"

section "Top-level directories under lib/ (files / lines)"
for d in lib/*/ apps/*/lib/*/; do
  [ -d "$d" ] || continue
  n=$(find "$d" -name '*.ex' | wc -l | tr -d ' ')
  l=$(find "$d" -name '*.ex' -print0 | xargs -0 cat 2>/dev/null | wc -l | tr -d ' ')
  echo "- $d — $n files / $l lines"
done

section "Largest modules (lines, public defs)"
find lib apps -name '*.ex' 2>/dev/null | while read -r f; do
  printf '%s %s %s\n' "$(wc -l < "$f" | tr -d ' ')" "$(grep -cE '^[[:space:]]+def [a-z_]' "$f")" "$f"
done | sort -rn | head -15 | awk '{printf "- %s — %s lines, %s public defs\n", $3, $1, $2}'

section "Contexts / Ash domains"
files_with 'use Ash\.Domain' | sed 's/^/- [Ash domain] /'
files_with 'use Ash\.Resource' | wc -l | sed 's/^/- Ash resources: /'
echo "- Phoenix contexts (modules directly under lib/<app>/ that call Repo):"
for f in lib/*/*.ex; do [ -f "$f" ] && grep -q 'Repo\.' "$f" && echo "  - $f"; done 2>/dev/null

section "Router and auth"
files_with 'use .*:router|Phoenix\.Router' | sed 's/^/- /'
g 'pipe_through|live_session|scope "' | grep -i router | head -40 | sed 's/^/  /'
files_with 'on_mount|def fetch_current_user|require_authenticated|current_scope' | head -20 | sed 's/^/- auth: /'

section "Background work"
echo "### Oban config"
grep -rnE '(^|[^a-z_])queues:|Oban\.Plugins\.|crontab|engine:|repo:.*Repo' config 2>/dev/null | head -30 | sed 's/^/  /'
echo "### Workers"
files_with 'use Oban\.Worker|use Oban\.Pro\.Worker' | while read -r f; do
  echo "- $f $(grep -hoE 'queue: *:[a-z_]+|max_attempts: *[0-9]+|unique: *\[[^]]*\]?' "$f" | tr '\n' ' ')"
done
echo "### AshOban triggers"
g 'trigger :|scheduled_actions|schedule ' | grep -v '^config' | head -30 | sed 's/^/  /'
echo "### Timers and loops"
g 'send_after|:timer\.send_interval|Quantum|Stream\.repeatedly' | head -30 | sed 's/^/  /'

section "Processes"
g 'use GenServer|use Agent|use Supervisor|use DynamicSupervisor|Task\.Supervisor|PartitionSupervisor|Registry' | grep -v test | sed 's/^/- /' | head -40
echo "### application.ex children"
for f in $(find lib apps -name application.ex 2>/dev/null); do echo "- $f"; sed -n '/children = \[/,/\]/p' "$f" | sed 's/^/    /'; done

section "External HTTP call sites (files)"
files_with '(^|[^a-zA-Z])Req\.(get|post|put|patch|delete|request|new)|Tesla|HTTPoison|Finch\.request|:httpc|ExAws' | while read -r f; do
  echo "- $f ($(grep -cE 'Req\.|Tesla|HTTPoison|Finch\.|:httpc|ExAws' "$f") refs; timeouts: $(grep -cE 'receive_timeout|recv_timeout|timeout:' "$f"))"
done

section "LLM / AI call sites (files)"
files_with '(^|[^a-z])(Anthropic|OpenAI|LangChain|Instructor|InstructorLite|ReqLLM|Bumblebee|Nx\.Serving)|api\.anthropic\.com|api\.openai\.com|openrouter|claude-|gpt-' | sed 's/^/- /'
echo "### Model literals"
g '"(claude-[a-z0-9.-]+|gpt-[a-z0-9.-]+|o[134]-[a-z]+|gemini-[a-z0-9.-]+)"' | head -20 | sed 's/^/  /'

section "AI dev-tool config in repo"
for f in CLAUDE.md AGENTS.md GEMINI.md .claude .agents .codex .gemini .kimi-code .mcp.json .cursor .cursorrules .github/copilot-instructions.md .windsurfrules .aider.conf.yml; do
  [ -e "$f" ] || continue
  if [ -d "$f" ]; then
    echo "- $f/ ($(find "$f" -type f | wc -l | tr -d ' ') files): $(find "$f" -maxdepth 2 \( -name '*.json' -o -name '*.md' -o -type d \) | grep -v "^$f$" | head -12 | tr '\n' ' ')"
  else
    echo "- $f ($(wc -l < "$f" | tr -d ' ') lines; tracked: $(git ls-files --error-unmatch "$f" >/dev/null 2>&1 && echo yes || echo no))"
  fi
done
[ -f .mcp.json ] && { echo "### .mcp.json servers"; grep -oE '"[A-Za-z0-9_-]+" *: *\{' .mcp.json | sed 's/^/  /'; }
grep -rhoE '"Bash\([^"]*\)"' .claude/settings*.json 2>/dev/null | sort -u | head -30 | sed 's/^/- allow: /'
grep -qs tidewave mix.exs && echo "- tidewave in mix.exs: $(grep -h tidewave mix.exs | tr -s ' ')"

section "Money-shaped schema fields"
g '(field|attribute) :[a-z_]*(price|amount|balance|credit|cost|fee|total|cents|tokens)[a-z_]*' | grep -v 'priv/repo' | sed 's/^/- /' | head -30
grep -rnE 'add :[a-z_]*(price|amount|balance|credit|cost|fee|total|cents)[a-z_]*' priv/repo/migrations 2>/dev/null | head -20 | sed 's/^/- (migration) /'
echo "### :float fields (money must not be float)"
g '(field|attribute|add) :[a-z_]+, *:float' | sed 's/^/- /' | head -20

section "GraphQL"
files_with 'use Absinthe\.Schema' | sed 's/^/- schema: /'
g 'max_complexity|analyze_complexity|token_limit' | sed 's/^/  /'
