#!/usr/bin/env bash
# Interaction map of an Elixir project from the compiler's cross-reference graph.
#   flows.sh [--depth N] > <out>/flows.md      (needs the project to compile; read-only otherwise)
# Groups files by their first N path segments under lib/ (default 2: app/context), then prints
# group sizes, fan-in/fan-out, group-to-group edges, a Mermaid flowchart, compile-time cycles,
# the supervision tree children and layering shortcuts. Compatible with macOS bash 3.2.
set -u
DEPTH=2
while [ $# -gt 0 ]; do
  case "$1" in
    --depth) DEPTH="$2"; shift ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
[ -f mix.exs ] || { echo "Run from the project root (no mix.exs here)." >&2; exit 2; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mix compile >"$TMP/compile.log" 2>&1 || { echo "mix compile failed, see output below" >&2; tail -20 "$TMP/compile.log" >&2; exit 1; }
mix xref graph --format plain >"$TMP/xref.txt" 2>"$TMP/xref.err" || { cat "$TMP/xref.err" >&2; exit 1; }

# file<TAB>dep<TAB>label   (label: compile|export|runtime)
awk '
  /^[^|` ]/ { cur=$1; next }
  { line=$0; sub(/^[|` -]+/, "", line); n=split(line, p, " "); lab="runtime";
    if (n > 1) { lab=p[2]; gsub(/[()]/, "", lab) }
    print cur "\t" p[1] "\t" lab }
' "$TMP/xref.txt" >"$TMP/edges.tsv"
awk '/^[^|` ]/ {print $1}' "$TMP/xref.txt" >"$TMP/files.txt"

group() { # stdin paths -> groups
  sed -E 's#^apps/[^/]+/lib/##; s#^lib/##; s#\.ex$##' | awk -F/ -v d="$DEPTH" '{g=$1; for(i=2;i<=d&&i<=NF;i++) g=g "/" $i; print g}'
}

paste "$TMP/files.txt" <(group <"$TMP/files.txt") >"$TMP/file_groups.tsv"
cut -f1 "$TMP/edges.tsv" | group >"$TMP/from.txt"
cut -f2 "$TMP/edges.tsv" | group >"$TMP/to.txt"
cut -f3 "$TMP/edges.tsv" >"$TMP/lab.txt"
paste "$TMP/from.txt" "$TMP/to.txt" "$TMP/lab.txt" | awk -F'\t' '$1!=$2' >"$TMP/gedges.tsv"

echo "# Flows: $(basename "$(pwd)") — $(date '+%Y-%m-%d')"
echo
echo "Groups are files under lib/ cut to $DEPTH path segments. Edges count file-level references between groups"
echo "(runtime calls, plus compile-time and export dependencies)."

echo; echo "## Groups"; echo
echo "| Group | Files | Lines | Depends on (groups) | Used by (groups) |"
echo "|---|---|---|---|---|"
cut -f2 "$TMP/file_groups.tsv" | sort -u | while read -r g; do
  files=$(awk -F'\t' -v g="$g" '$2==g{print $1}' "$TMP/file_groups.tsv")
  n=$(printf '%s\n' "$files" | grep -c .)
  l=$(printf '%s\n' "$files" | xargs cat 2>/dev/null | wc -l | tr -d ' ')
  out=$(awk -F'\t' -v g="$g" '$1==g{print $2}' "$TMP/gedges.tsv" | sort -u | grep -c .)
  in=$(awk -F'\t' -v g="$g" '$2==g{print $1}' "$TMP/gedges.tsv" | sort -u | grep -c .)
  echo "| $g | $n | $l | $out | $in |"
done

echo; echo "## Edges between groups"; echo
echo "| From | To | Refs | compile | export | runtime |"
echo "|---|---|---|---|---|---|"
awk -F'\t' '{k=$1 "\t" $2; t[k]++; c[k, $3]++}
  END {for (k in t) {split(k, a, "\t"); printf "| %s | %s | %d | %d | %d | %d |\n", a[1], a[2], t[k], c[k,"compile"], c[k,"export"], c[k,"runtime"]}}' \
  "$TMP/gedges.tsv" | sort -t'|' -k4,4nr

echo; echo "## Flowchart"; echo
echo "Thick arrows carry compile-time dependencies. Add external systems (DBs, APIs, queues) from stack.md by hand."
echo; echo '```mermaid'
echo "flowchart LR"
cut -f2 "$TMP/file_groups.tsv" | sort -u | awk -F/ '{top=$1; id=$0; gsub(/[^A-Za-z0-9_]/, "_", id); lab=$0; sub(/^[^\/]*\//, "", lab); m[top]=m[top] "    " id "[\"" lab "\"]\n"}
  END {for (t in m) {tid=t; gsub(/[^A-Za-z0-9_]/, "_", tid); printf "  subgraph %s_top[\"%s\"]\n%s  end\n", tid, t, m[t]}}'
awk -F'\t' '{k=$1 "\t" $2; t[k]++; if ($3=="compile") c[k]++}
  END {for (k in t) {split(k, a, "\t"); f=a[1]; g=a[2]; gsub(/[^A-Za-z0-9_]/, "_", f); gsub(/[^A-Za-z0-9_]/, "_", g);
       printf "  %s %s|%d| %s\n", f, (c[k] ? "==>" : "-->"), t[k], g}}' "$TMP/gedges.tsv" | sort
echo '```'

echo; echo "## Compile-time cycles"; echo
mix xref graph --format cycles --label compile-connected 2>/dev/null | head -40 | sed 's/^/    /'

echo; echo "## Supervision tree (application children)"; echo
for f in $(find lib apps -name application.ex 2>/dev/null); do
  echo "### $f"; echo; echo '```elixir'
  sed -n '/children = /,/^[[:space:]]*\]/p' "$f"
  echo '```'
done

echo; echo "## Layering shortcuts"; echo
echo "### Web layer calling a Repo or Ecto.Query directly"
grep -rnE 'Repo\.[a-z_]+!?\(|import Ecto\.Query|from\(? *[a-z_]+ in ' lib/*_web apps/*_web 2>/dev/null | head -30 | sed 's/^/- /'
echo "### Domain layer referencing the web layer"
for w in lib/*_web apps/*/lib/*_web; do
  [ -d "$w" ] || continue
  web_mod=$(basename "$w" | awk -F_ '{for(i=1;i<=NF;i++) printf "%s", toupper(substr($i,1,1)) substr($i,2)}')
  grep -rnE "${web_mod}[.]" "$(dirname "$w")" --include='*.ex' 2>/dev/null | grep -v "^$w" | grep -vE '/(application|router|telemetry|endpoint)\.ex:' | head -20 | sed 's/^/- /'
done
exit 0
