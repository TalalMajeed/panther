#!/bin/bash
# Panther repository check, run at session start: reports what the current
# repository is missing under the Panther rules so Claude fixes it first.

input=$(cat)
cwd=$(printf '%s' "$input" | /usr/bin/jq -r '.cwd // empty' 2>/dev/null)
[ -n "$cwd" ] && cd "$cwd" 2>/dev/null || exit 0
top=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
dev="${PANTHER_DEV_ROOT:-$HOME/Development}"
name=$(basename "$top")
notes=""

missing=""
[ -f "$top/CLAUDE.md" ] || missing="$missing CLAUDE.md"
[ -f "$top/README.md" ] || missing="$missing README.md"
[ -n "$missing" ] && notes="$notes
- This repository is missing:$missing. Every repository must have both: create them now, before other work, following the project-management skill (README: summary, setup, run, test, deploy; CLAUDE.md: stack, commands, project-specific rules). Tell the user you added them."

case "$top" in
  "$dev"/*) ;;
  *) notes="$notes
- This repository is outside $dev. All code must live in $dev: tell the user and offer to move it." ;;
esac

case "$name" in
  .panther.*) ;;
  *) printf '%s' "$name" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$' || notes="$notes
- The repository folder name '$name' breaks the naming rule (lowercase, hyphens only where needed): tell the user and offer to rename it." ;;
esac

[ -n "$notes" ] && printf 'Panther: checks for the repository at %s%s\n' "$top" "$notes"
exit 0
