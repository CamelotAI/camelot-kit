#!/usr/bin/env bash
# Install CamelotKit skills.
#   install.sh [skill...]                link skills for your user: ~/.agents/skills + ~/.claude/skills
#   install.sh --legacy [skill...]       also ~/.codex/skills and ~/.kimi/skills (older Codex / kimi-cli)
#   install.sh --check [skill...]        report where each skill is visible, change nothing
#   install.sh --project DIR [skill...]  copy skills into DIR/.agents/skills and add DIR/.claude/skills
#                                        links (relative, so they survive a clone into a Camelot runner)
#   --force                              with --project: replace existing copies
# No skill names = all skills under skills/. Compatible with macOS bash 3.2.
set -u
KIT="$(cd "$(dirname "$0")" && pwd -P)"
LEGACY=0; CHECK=0; FORCE=0; PROJECT=""; SKILLS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --legacy) LEGACY=1 ;;
    --check) CHECK=1 ;;
    --force) FORCE=1 ;;
    --project) PROJECT="$2"; shift ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) SKILLS="$SKILLS $1" ;;
  esac
  shift
done
if [ -z "$SKILLS" ]; then
  for d in "$KIT"/skills/*/; do [ -f "$d/SKILL.md" ] && SKILLS="$SKILLS $(basename "$d")"; done
fi

status=0
user_link() { # dir name
  d="$1"; n="$2"; src="$KIT/skills/$n"; t="$d/$n"
  if [ -L "$t" ] && [ "$(cd "$t" 2>/dev/null && pwd -P)" = "$src" ]; then echo "ok       $t"; return; fi
  if [ -e "$t" ] || [ -L "$t" ]; then echo "skip     $t (exists, not a link to this kit)"; status=1; return; fi
  if [ $CHECK = 1 ]; then echo "missing  $t"; return; fi
  mkdir -p "$d" && ln -s "$src" "$t" && echo "linked   $t -> $src"
}

project_install() { # name
  n="$1"; src="$KIT/skills/$n"; dst="$PROJECT/.agents/skills/$n"; cl="$PROJECT/.claude/skills/$n"
  if [ $CHECK = 1 ]; then
    if [ -e "$dst" ]; then echo "ok       $dst"; else echo "missing  $dst"; fi
  elif [ -e "$dst" ] && [ $FORCE = 0 ]; then echo "skip     $dst (exists; --force to replace)"; status=1
  else
    rm -rf "$dst"; mkdir -p "$(dirname "$dst")"; cp -R "$src" "$dst"; echo "copied   $dst"
  fi
  if [ -L "$cl" ] || [ -e "$cl" ]; then echo "ok       $cl"
  elif [ $CHECK = 1 ]; then echo "missing  $cl"
  else mkdir -p "$(dirname "$cl")"; ln -s "../../.agents/skills/$n" "$cl"; echo "linked   $cl -> ../../.agents/skills/$n"; fi
}

for n in $SKILLS; do
  [ -f "$KIT/skills/$n/SKILL.md" ] || { echo "unknown skill: $n" >&2; status=1; continue; }
  if [ -n "$PROJECT" ]; then
    [ -d "$PROJECT" ] || { echo "no such project dir: $PROJECT" >&2; exit 2; }
    project_install "$n"
  else
    user_link "$HOME/.agents/skills" "$n"
    user_link "$HOME/.claude/skills" "$n"
    if [ $LEGACY = 1 ]; then user_link "$HOME/.codex/skills" "$n"; user_link "$HOME/.kimi/skills" "$n"; fi
  fi
done
[ -n "$PROJECT" ] && [ $CHECK = 0 ] && echo "Next: commit .agents/skills and .claude/skills in $PROJECT so Camelot runners get them."
exit $status
