#!/usr/bin/env bash
# Frameworks and outside dependencies of an Elixir project. Read-only, no compilation (grep only).
#   stack.sh > <out>/stack.md
# Sections: Elixir deps by architectural role, repos and adapters, services from compose/deploy
# files, env vars, outbound hosts, OS processes, schedulers, PubSub/messaging, deploy targets.
# Compatible with macOS bash 3.2.
set -u
[ -f mix.exs ] || { echo "Run from the project root (no mix.exs here)." >&2; exit 2; }

SRC="lib apps config"
section() { echo; echo "## $1"; echo; }
g() { grep -rnE --include='*.ex' --include='*.exs' "$@" $SRC 2>/dev/null | grep -v '/deps/' ; }
none() { [ -n "$1" ] && printf '%s\n' "$1" || echo "_none found_"; }

role() { # dep name -> architectural role
  case "$1" in
    phoenix|phoenix_live_view|phoenix_html|phoenix_ecto|cinder|remote_ip|hammer|cors_plug|corsica|phoenix_pubsub|phoenix_template|plug|plug_cowboy|bandit|cowboy|websock*|absinthe*|open_api_spex|phoenix_live_dashboard|live_svelte|live_vue|live_react|surface) echo web ;;
    ash|ash_phoenix|ash_admin|ash_json_api|ash_graphql|ash_state_machine|ash_paper_trail|ash_archival|ash_money|ash_cloak|ash_double_entry|ash_rate_limiter|ash_events|ash_ai|ash_typescript|spark|reactor|commanded*|eventstore|ex_machina) echo domain ;;
    ecto|ecto_sql|postgrex|myxql|ecto_sqlite3|exqlite|tds|ash_postgres|ash_sqlite|ash_mysql|ch|ecto_ch|ash_clickhouse|pillar|mongodb*|redix|cachex|nebulex*|con_cache|mnesia*|memento|khepri|ex_aws_s3|waffle*|arc*|timescale|pgvector|geo_postgis|ecto_psql_extras|ex_money_sql|paper_trail|polymorphic_embed|flop*|scrivener*|ash_csv|ash_cubdb|cubdb|elasticsearch|snap|meilisearch*) echo data ;;
    oban*|ash_oban|quantum|exq|verk|honeydew|broadway*|gen_stage|flow|rihanna|que) echo jobs ;;
    ash_authentication*|guardian*|pow*|ueberauth*|bcrypt_elixir|argon2_elixir|pbkdf2_elixir|joken|jose|assent|phx_gen_auth|bodyguard|let_me|nimble_totp|wax_|webauthn*) echo auth ;;
    req|req_*|finch|mint|tesla|httpoison|hackney|gun|swoosh|bamboo|resend|postmark|gen_smtp|mailjet*|ex_aws*|stripity_stripe|stripe*|goth|google_api_*|grpc|protobuf|amqp|kafka_ex|brod|kaffe|gnat|ex_twilio|slack*|nostrum|tortoise*|emqtt*|websockex|fresh|tzdata|ex_cldr*) echo integration ;;
    telemetry*|opentelemetry*|open_telemetry*|sentry|appsignal*|new_relic*|honeybadger|logger_json|logger_*|prom_ex|telemetry_metrics_prometheus*|error_tracker|posthog*|spandex*|statix|instream) echo observability ;;
    langchain|instructor*|req_llm|openai*|anthropix|anthropic*|bumblebee|nx|exla|axon|scholar|ollama|hermes_mcp|tidewave|usage_rules) echo ai ;;
    libcluster|horde|swarm|dns_cluster|fly_*|syn|pogo|partisan|delta_crdt|ra) echo cluster ;;
    rustler*|zigler|elixir_make|nif_*|muontrap|erlexec|porcelain|exile) echo native ;;
    tailwind|esbuild|heroicons|dart_sass|bun|phoenix_storybook|ex_icon) echo assets ;;
    credo|dialyxir|sobelow|mix_audit|ex_doc|excoveralls|mox|mimic|hammox|bypass|floki|lazy_html|wallaby|hound|benchee|stream_data|ex_check|styler|recode|igniter|faker|ash_credo|doctor|junit_formatter|mix_test_watch|phoenix_live_reload|ex_slop|boundary|dotenv*|dotenvy|live_debugger|sourceror|mix_unused) echo dev-test ;;
    *) echo other ;;
  esac
}

echo "# Stack: $(basename "$(pwd)") — $(date '+%Y-%m-%d')"
echo
echo "- Elixir requirement: $(grep -hoE 'elixir: *"[^"]+"' mix.exs apps/*/mix.exs 2>/dev/null | head -1)"
[ -f .tool-versions ] && echo "- .tool-versions: $(tr '\n' ';' < .tool-versions)"
[ -f mise.toml ] && echo "- mise.toml: $(grep -E '^(elixir|erlang|nodejs|node) *=' mise.toml | tr '\n' ';')"
echo "- Umbrella: $( [ -d apps ] && echo "yes ($(ls apps | tr '\n' ' '))" || echo no )"

section "Elixir dependencies by role"
echo "Role, dep, requirement from mix.exs, locked version from mix.lock, flags (only/runtime/override/git)."
echo
echo "| Role | Dep | Requirement | Locked | Flags |"
echo "|---|---|---|---|---|"
for mixfile in mix.exs apps/*/mix.exs; do
  [ -f "$mixfile" ] || continue
  # one dep tuple per line is the overwhelming convention; multi-line tuples keep their first line
  grep -E '^[[:space:]]*\{:[a-z0-9_]+,' "$mixfile" | while IFS= read -r line; do
    name=$(printf '%s' "$line" | sed -E 's/^[[:space:]]*\{:([a-z0-9_]+),.*/\1/')
    req=$(printf '%s' "$line" | grep -oE '"[~>=<. 0-9a-z+-]+"' | head -1 | tr -d '"')
    flags=$(printf '%s' "$line" | grep -oE '(only|runtime|override|github|git|path|in_umbrella): *(\[[^]]*\]|[^,}]+)' | tr '\n' ' ' | sed 's/|/\\|/g')
    locked=$(grep -E "^ *\"$name\": \{" mix.lock 2>/dev/null | head -1 | sed -E 's/.*\{:hex, *:[a-z0-9_]+, *"([^"]+)".*/\1/; s/.*\{:git, *"([^"]+)", *"([0-9a-f]{7})[0-9a-f]*".*/git \2/')
    case "$locked" in *'{'*) locked="?";; esac
    printf '| %s | %s | %s | %s | %s |\n' "$(role "$name")" "$name" "${req:-}" "${locked:-}" "${flags:-}"
  done
done | sort -t'|' -k2,2 -k3,3

section "Repos and data stores"
for f in $(grep -rlE 'use (Ecto\.Repo|AshPostgres\.Repo|AshSqlite\.Repo|AshClickhouse\.Repo)' lib apps 2>/dev/null); do
  echo "- $f: $(grep -hoE 'use [A-Za-z.]+Repo|adapter: *[A-Za-z.]+|otp_app: *:[a-z_]+' "$f" | tr '\n' ' ')"
done
echo "### ecto_repos"
grep -rnE 'ecto_repos:' config 2>/dev/null | sed 's/^/- /'
echo "### Caches, KV and in-memory stores"
none "$(g ':ets\.new|Cachex\.start|Nebulex|:persistent_term\.put|ConCache|Redix\.start|:mnesia\.' | grep -v '_test.exs' | head -20 | sed 's/^/- /')"

section "Services in compose, container and deploy files"
for f in docker-compose*.yml docker-compose*.yaml compose*.yml compose*.yaml; do
  [ -f "$f" ] || continue
  echo "### $f"
  awk '/^services:/{s=1;next} s&&/^[^ #]/{s=0} s&&/^  [A-Za-z0-9_-]+:/{svc=$1} s&&/image:/{print "- " svc " " $2}' "$f"
done
for f in Dockerfile* */Dockerfile; do
  [ -f "$f" ] || continue
  echo "### $f"; grep -E '^FROM|apt-get install|apk add' "$f" | sed 's/^/- /' | cut -c1-200
done
for f in fly.toml render.yaml app.json Procfile railway.json railway.toml heroku.yml .gigalixir/* rel/env.sh.eex; do
  [ -f "$f" ] && echo "- deploy file: $f"
done
for d in k8s kubernetes helm deploy infra terraform .kamal config/deploy.yml; do
  [ -e "$d" ] && echo "- deploy dir/file: $d ($(find "$d" -type f 2>/dev/null | wc -l | tr -d ' ') files)"
done
ls .github/workflows/*.yml .github/workflows/*.yaml 2>/dev/null | sed 's/^/- CI workflow: /'
grep -hE '^\s+image: ' .github/workflows/*.y*ml 2>/dev/null | sort -u | sed 's/^ */- CI service /'

section "Environment variables read at runtime"
echo "| Var | Read in |"
echo "|---|---|"
g 'System\.(get_env|fetch_env!?)\("[A-Z0-9_]+"|env!?\("[A-Z0-9_]+"' \
  | sed -E 's/^([^:]+):[0-9]+:.*(System\.[a-z_!]+|env!?)\("([A-Z0-9_]+)".*/\3 \1/' \
  | sort -u | awk '{a[$1]=a[$1] (a[$1]?", ":"") $2} END{for(k in a) printf "| %s | %s |\n", k, a[k]}' | sort

section "Outbound hosts (URL literals in lib/ and config/)"
grep -rhoE --include='*.ex' --include='*.exs' 'https?://[A-Za-z0-9.-]+\.[a-z]{2,}' $SRC 2>/dev/null \
  | sed -E 's#https?://##' | grep -vE '^(localhost|127\.|0\.0\.0\.0|example\.|www\.w3\.org|hexdocs\.pm|github\.com|schemas\.|json-schema\.org)' | grep -vE 'hexdocs\.pm$' \
  | sort | uniq -c | sort -rn | head -40 | awk '{printf "- %s (%s refs)\n", $2, $1}'
echo "### Files calling HTTP clients"
none "$(grep -rlE --include='*.ex' '(^|[^A-Za-z])(Req|Finch|Tesla|HTTPoison|Mint\.HTTP|:httpc|ExAws|Goth|Stripe)\.' lib apps 2>/dev/null | sort | sed 's/^/- /')"

section "OS processes, ports and NIFs"
none "$(g 'System\.cmd\(|System\.shell\(|Port\.open\(|:os\.cmd\(|MuonTrap\.|Exile\.|use Rustler|use Zig' | grep -v '_test.exs' | head -30 | sed 's/^/- /')"

section "Schedulers and timers"
echo "### Oban / Quantum cron in config"
none "$(grep -rnE 'crontab|Oban\.Plugins\.Cron|\{"[0-9*@/, -]+", *[A-Z]|schedule: *"|Quantum' config lib apps 2>/dev/null | grep -v '_test.exs' | head -40 | sed 's/^/- /')"
echo "### AshOban triggers and scheduled actions"
none "$(g 'scheduler_cron|schedule +"|trigger +:|scheduled_actions' | head -40 | sed 's/^/- /')"
echo "### Process timers"
none "$(g 'Process\.send_after|:timer\.(send_interval|apply_interval|send_after)|Stream\.interval' | grep -v '_test.exs' | head -30 | sed 's/^/- /')"
echo "### Outside the app (CI, k8s, crontab files)"
none "$(grep -rnE 'cron:|schedule:|kind: *CronJob' .github/workflows k8s kubernetes helm deploy 2>/dev/null | head -20 | sed 's/^/- /'; ls crontab* 2>/dev/null | sed 's/^/- /')"

section "Messaging and real-time"
echo "### PubSub topics"
none "$(g '(PubSub|Endpoint)\.(broadcast|broadcast_from|local_broadcast|subscribe)!?\(' | grep -v '_test.exs' | head -40 | sed 's/^/- /')"
echo "### Ash notifiers, channels, presence, brokers"
none "$(g 'notifiers:|pub_sub do|use Phoenix\.(Channel|Presence|Socket)|use Broadway|use GenStage|AMQP\.|:brod\.|KafkaEx|Gnat\.' | grep -v '_test.exs' | head -30 | sed 's/^/- /')"
echo "### Clustering"
none "$(grep -rnE 'libcluster|topologies:|DNSCluster|dns_cluster_query' config lib 2>/dev/null | head -10 | sed 's/^/- /')"

section "Non-Elixir code shipped with the app"
[ -f assets/package.json ] && { echo "### assets/package.json dependencies"; sed -n '/"dependencies"/,/}/p' assets/package.json | grep -E '^ *"' | grep -v dependencies | sed 's/^ */- /'; }
[ -f package.json ] && { echo "### package.json dependencies"; sed -n '/"dependencies"/,/}/p' package.json | grep -E '^ *"' | grep -v dependencies | sed 's/^ */- /'; }
find native priv -maxdepth 2 \( -name Cargo.toml -o -name '*.py' -o -name requirements.txt -o -name go.mod \) 2>/dev/null | sed 's/^/- /'
exit 0
