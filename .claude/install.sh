#!/bin/bash
# Link this repo's Claude Code setup into ~/.claude, so the repo is the source of truth.
#   .claude/install.sh           create or fix the links (existing files are backed up first)
#   .claude/install.sh --check   only report each link's state; changes nothing
here=$(cd "$(dirname "$0")" && pwd)
home=${CLAUDE_HOME:-$HOME/.claude}
backup="$home/secret-agents-backups/$(date +%Y%m%d-%H%M%S)"
check=0; [ "$1" = "--check" ] && check=1

# repo path (relative to this folder) -> path in ~/.claude
LINKS=(
  "user/settings.json:settings.json"
  "user/CLAUDE.md:CLAUDE.md"
  "user/hooks:hooks"
  "statusline/statusline-command.sh:statusline-command.sh"
)

GRN=$'\033[32m'; YEL=$'\033[33m'; RED=$'\033[31m'; RST=$'\033[0m'
problems=0
mkdir -p "$home"
for pair in "${LINKS[@]}"; do
  src="$here/${pair%%:*}" dst="$home/${pair#*:}" name=${pair#*:}
  if [ "$(readlink "$dst")" = "$src" ]; then
    printf '%sok%s       %s\n' "$GRN" "$RST" "$name"; continue
  fi
  if [ -L "$dst" ];   then state="links elsewhere ($(readlink "$dst"))"
  elif [ -e "$dst" ]; then state="is a regular file or folder, not a link"
  else                     state="missing"; fi
  if [ $check -eq 1 ]; then
    printf '%sproblem%s  %s %s\n' "$RED" "$RST" "$name" "$state"; problems=1; continue
  fi
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    mkdir -p "$backup" && mv "$dst" "$backup/" && printf '%sbacked up%s %s to %s\n' "$YEL" "$RST" "$name" "$backup"
  fi
  ln -s "$src" "$dst" && printf '%slinked%s   %s -> %s\n' "$GRN" "$RST" "$name" "$src"
done
[ $check -eq 1 ] && [ $problems -eq 1 ] && echo "Run .claude/install.sh to fix."
exit $problems
