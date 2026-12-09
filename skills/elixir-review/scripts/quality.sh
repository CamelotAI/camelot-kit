#!/usr/bin/env bash
# Tool gate for an Elixir project. Runs whatever tools the project has, records results, prints a table.
#   quality.sh [--fast] [--no-test] [--out DIR]
#   --fast     skip dialyzer and tests (PR mode)
#   --no-test  skip tests only
#   --out DIR  where to write per-tool logs (default: .review/quality)
# Never modifies source files (format runs with --check-formatted). Compatible with macOS bash 3.2.
set -u

FAST=0; NOTEST=0; OUT=".review/quality"
while [ $# -gt 0 ]; do
  case "$1" in
    --fast) FAST=1; NOTEST=1 ;;
    --no-test) NOTEST=1 ;;
    --out) OUT="$2"; shift ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
  shift
done

[ -f mix.exs ] || { echo "No mix.exs in $(pwd). Run from the project root (umbrella root is fine)." >&2; exit 2; }
mkdir -p "$OUT"
case "$OUT" in .review*) EXCL=1 ;; *) EXCL=0 ;; esac
if [ "$EXCL" = 1 ] && [ -d .git ] && ! grep -qx '.review/' .git/info/exclude 2>/dev/null; then echo '.review/' >> .git/info/exclude; fi

has_dep() { grep -Eq "\"$1\": *\{" mix.lock 2>/dev/null; }
ver() { grep -E "^ *\"$1\": *\{:hex" mix.lock 2>/dev/null | sed -E 's/.*:hex, :[a-z0-9_]+, "([^"]+)".*/\1/' | head -1; }

RESULTS=""
add() { RESULTS="${RESULTS}| $1 | $2 | $3 |
"; }

run() { # name, command...
  name="$1"; shift
  log="$OUT/$name.log"
  start=$(date +%s)
  "$@" > "$log" 2>&1
  rc=$?
  dur=$(( $(date +%s) - start ))
  if [ $rc -eq 0 ]; then st="PASS"; else st="FAIL (rc=$rc)"; fi
  note="$(grep -v '^[[:space:]]*$' "$log" | tail -n 2 | tr '\n' ' ' | tr '|' '/' | cut -c1-140)"
  add "$name" "$st (${dur}s)" "$note"
  printf '%-22s %s\n' "$name" "$st" >&2
}
skip() { add "$1" "SKIPPED" "$2"; printf '%-22s SKIPPED (%s)\n' "$1" "$2" >&2; }

echo "Running tool gate in $(pwd) → logs in $OUT" >&2
[ -d deps ] || run deps.get mix deps.get

run format mix format --check-formatted
MIX_ENV=test run compile mix compile --warnings-as-errors --force
run deps.unlock mix deps.unlock --check-unused
run hex.audit mix hex.audit
if has_dep mix_audit; then run deps.audit mix deps.audit; else skip deps.audit "mix_audit not in deps"; fi
if has_dep credo; then run credo mix credo --strict; else skip credo "credo not in deps"; fi
if has_dep sobelow; then
  if [ -f .sobelow-conf ]; then run sobelow mix sobelow --config --exit; else run sobelow mix sobelow --exit; fi
else skip sobelow "sobelow not in deps"; fi
if has_dep excellent_migrations; then run excellent_migrations mix excellent_migrations.check_safety
else skip excellent_migrations "not in deps"; fi
run xref.cycles mix xref graph --format cycles --label compile-connected --fail-above 0
if [ $FAST -eq 1 ]; then skip dialyzer "--fast"
elif has_dep dialyxir; then run dialyzer mix dialyzer
else skip dialyzer "dialyxir not in deps"; fi
if [ $NOTEST -eq 1 ]; then skip test "--fast/--no-test"
elif has_dep excoveralls; then MIX_ENV=test run coveralls mix coveralls
else MIX_ENV=test run test mix test --warnings-as-errors --cover; fi

# Config smells: disabled checks, skip files
CREDO_OFF=0; [ -f .credo.exs ] && CREDO_OFF=$(grep -Ec '\{Credo\.Check\.[A-Za-z.]+, *false\}' .credo.exs)
SOB_SKIPS=0; [ -f .sobelow-skips ] && SOB_SKIPS=$(grep -c . .sobelow-skips)
DIA_IGN=0; for f in .dialyzer_ignore.exs dialyzer.ignore-warnings; do [ -f "$f" ] && DIA_IGN=$(grep -c . "$f"); done

echo "# Tool baseline: $(basename "$(pwd)") — $(date '+%Y-%m-%d %H:%M')"
echo
echo "| Check | Result | Last output |"
echo "|---|---|---|"
printf '%s' "$RESULTS"
echo
echo "## Config smells"
echo "- .credo.exs checks disabled: $CREDO_OFF"
echo "- .sobelow-skips entries: $SOB_SKIPS"
echo "- dialyzer ignore entries: $DIA_IGN"
echo "- CI workflows: $(ls .github/workflows 2>/dev/null | tr '\n' ' ' || true)"
if [ -d .github/workflows ]; then
  echo "- CI mentions: $(for t in credo sobelow dialyzer deps.audit hex.audit coveralls excellent_migrations format warnings-as-errors; do grep -rqs -- "$t" .github/workflows && printf '%s ' "$t"; done)"
  grep -rqs 'continue-on-error: *true' .github/workflows && echo "- ⚠ continue-on-error found in CI"
fi
echo
echo "## Versions"
echo "- $(elixir --version 2>/dev/null | grep -E 'Elixir|Erlang' | tr '\n' ' ')"
for d in phoenix phoenix_live_view ecto ecto_sql postgrex oban oban_pro oban_web ash ash_postgres ash_oban absinthe req tesla; do
  v="$(ver $d)"; [ -n "$v" ] && echo "- $d $v"
done
echo
echo "Logs: $OUT/<check>.log"
