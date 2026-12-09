#!/usr/bin/env bash
# Risk flags for an Elixir review.
#   risk-grep.sh --diff [BASE]   added lines of BASE...HEAD (default: origin/main, then main)
#   risk-grep.sh --repo          whole repo (lib/, config/, priv/repo/migrations, test excluded)
# Options: --all (no per-category line cap), --max N (default 40), --staged / --worktree (diff mode:
# include uncommitted changes).
# Output: per category "## name (count)" + "path:line: code". Compatible with macOS bash 3.2.
set -u

MODE=""; BASE=""; MAX=40; INCLUDE_WT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --diff) MODE=diff; if [ $# -gt 1 ] && [ "${2#--}" = "$2" ]; then BASE="$2"; shift; fi ;;
    --repo) MODE=repo ;;
    --all) MAX=0 ;;
    --max) MAX="$2"; shift ;;
    --worktree|--staged) INCLUDE_WT=1 ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
  shift
done
[ -z "$MODE" ] && { sed -n '2,8p' "$0"; exit 2; }

TMP="$(mktemp -t riskgrep.XXXXXX)"; trap 'rm -f "$TMP"' EXIT

if [ "$MODE" = diff ]; then
  if [ -z "$BASE" ]; then
    if git rev-parse --verify -q origin/main >/dev/null; then BASE=origin/main
    elif git rev-parse --verify -q main >/dev/null; then BASE=main
    else BASE=origin/master; fi
  fi
  MB="$(git merge-base "$BASE" HEAD 2>/dev/null)" || { echo "cannot find merge-base with $BASE" >&2; exit 2; }
  if [ "$INCLUDE_WT" = 1 ]; then RANGE="$MB"; else RANGE="$MB...HEAD"; fi
  echo "# Risk flags: diff $BASE (merge-base ${MB:0:10}) → $( [ $INCLUDE_WT = 1 ] && echo 'working tree' || echo HEAD)"
  echo "# Changed files:"
  git diff --no-ext-diff --name-status $RANGE | sed 's/^/#   /'
  echo "# Size: $(git diff --no-ext-diff --shortstat $RANGE)"
  AICFG="$(git diff --no-ext-diff --name-only $RANGE | grep -E '(^|/)(CLAUDE\.md|AGENTS\.md|GEMINI\.md|\.mcp\.json|\.claude/|\.agents/|\.codex/|\.gemini/|\.kimi-code/|\.cursor|\.cursorrules|copilot-instructions\.md|\.windsurfrules)' | tr '\n' ' ')"
  [ -n "$AICFG" ] && echo "# AI config changed: $AICFG"
  MIGS="$(git diff --no-ext-diff --name-only $RANGE | grep -E 'priv/.*/migrations/' | tr '\n' ' ')"
  [ -n "$MIGS" ] && echo "# Migrations changed: $MIGS"
  # added lines as path:line:code (only Elixir/HEEx/config/migration-ish files)
  git diff --no-ext-diff -U0 --no-color $RANGE -- '*.ex' '*.exs' '*.heex' '*.eex' '*.leex' 'mix.lock' '.mcp.json' 'CLAUDE.md' 'AGENTS.md' 'GEMINI.md' '.claude/*' '.agents/*' '.codex/*' '.gemini/*' '.kimi-code/*' \
  | awk '
      /^\+\+\+ / { f=$2; sub(/^b\//,"",f); next }
      /^@@ / { split($3,a,","); n=substr(a[1],2)+0; next }
      /^\+/ { if (f!="/dev/null") { print f ":" n ": " substr($0,2) }; n++; next }
    ' > "$TMP"
else
  echo "# Risk flags: whole repo $(pwd)"
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git grep -n -I -E '.' -- 'lib/*' 'config/*' 'priv/repo/migrations/*' 'mix.exs' \
      ':!*.png' ':!*.svg' ':!*.css' ':!*.js' 2>/dev/null > "$TMP"
  else
    grep -rnI -E '.' lib config priv/repo/migrations mix.exs 2>/dev/null > "$TMP"
  fi
fi

TOTAL_LINES=$(wc -l < "$TMP" | tr -d ' ')
echo "# Lines scanned: $TOTAL_LINES"
echo

# category | file filter regex (on path) | code regex (extended)
emit() {
  name="$1"; pathre="$2"; re="$3"
  hits="$(awk -v pr="$pathre" '
      { i=index($0,":"); p=substr($0,1,i-1); if (pr=="" || p ~ pr) print }' "$TMP" \
    | grep -E -i -- "$re" 2>/dev/null)"
  [ -z "$hits" ] && { echo "## $name (0)"; echo; return; }
  cnt=$(printf '%s\n' "$hits" | wc -l | tr -d ' ')
  echo "## $name ($cnt)"
  if [ "$MODE" = repo ]; then
    echo "Top files:"
    printf '%s\n' "$hits" | cut -d: -f1 | sort | uniq -c | sort -rn | head -n 15 \
      | awk '{printf "  %5d  %s\n", $1, $2}'
    echo "Lines:"
  fi
  if [ "$MAX" -gt 0 ] && [ "$cnt" -gt "$MAX" ]; then
    printf '%s\n' "$hits" | head -n "$MAX" | cut -c1-220
    echo "… $((cnt-MAX)) more (use --all)"
  else
    printf '%s\n' "$hits" | cut -c1-220
  fi
  echo
}

CODE='\.(ex|exs|heex|eex|leex)$'
emit money "$CODE" '(^|[^a-z_])(price|amount|balance|credits?|charge|refund|payout|invoice|billing|stripe|paddle|currency|cents|fee|wallet|quota|cost)([^a-z_]|$)|:float|Decimal\.'
emit loops "$CODE" 'use Oban\.Worker|Oban\.insert|Oban\.Plugins\.Cron|crontab|trigger :|AshOban|send_after|:timer\.(send_interval|apply_interval)|Process\.sleep|max_attempts|backoff|:snooze|retry|Quantum|Stream\.(repeatedly|iterate|resource)'
emit transactions "$CODE" 'Repo\.(transaction|transact|update_all|delete_all|insert_all)|Ecto\.Multi|Multi\.(new|run|insert|update)|lock: |FOR (NO KEY )?UPDATE|SKIP LOCKED|on_conflict|advisory|isolation'
emit migrations 'priv/repo/migrations/' 'create (unique_)?index|alter table|modify |rename |remove |references\(|null: false|execute|drop |constraint|concurrently|disable_ddl_transaction'
emit external "$CODE" '(^|[^a-z])Req\.(get|post|put|patch|delete|request|new)|Tesla|HTTPoison|Finch\.|:httpc|Mint\.HTTP|ExAws|GenServer\.call|Task\.await'
emit security "$CODE" 'String\.to_atom|binary_to_term|Code\.eval|System\.cmd|:os\.cmd|Port\.open|[^_a-z]raw\(|Phoenix\.HTML\.raw|fragment\("[^"]*#\{|authorize\?: false|bypass|skip_authorization|put_session|delete_session|send_file|send_download|File\.(read|write|rm|cp)|Path\.(join|expand)|secure_compare|verify_signature|cast\([^)]*(role|admin|tenant|org_id|balance|verified)'
emit liveview "$CODE" 'def mount\(|def handle_event\(|def handle_params\(|connected\?|assign_async|start_async|stream\(|PubSub\.(subscribe|broadcast)|on_mount|live_session|allow_upload'
emit graphql "$CODE" 'use Absinthe|Absinthe\.|mutation do|middleware [A-Z]|max_complexity|analyze_complexity|token_limit|Dataloader'
emit ash "$CODE" 'use Ash\.|policies do|policy |authorize_if|forbid_if|bypass|actor: |Ash\.(read|create|update|destroy)|change manage_relationship'
emit ai '' '(^|[^a-z])(Anthropic|OpenAI|LangChain|Instructor|InstructorLite|ReqLLM|Bumblebee|Nx\.Serving)\.|api\.anthropic\.com|api\.openai\.com|openrouter|"(claude|gpt|gemini)-[a-z0-9.-]+"|max_tokens|tool_choice|mcpServers|dangerously-skip-permissions|System\.cmd\("(claude|codex|aider|docker|podman)"|MuonTrap|ExCmd|"Bash\('
emit config 'config/|runtime\.exs|\.mcp\.json|\.claude/|\.agents/|\.codex/|\.gemini/|\.kimi-code/' 'System\.(get_env|fetch_env)|secret|api_key|apikey|password|token|signing_salt|force_ssl|check_origin|same_site|pool_size|queues:|plugins:'
