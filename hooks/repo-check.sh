#!/bin/bash
# Panther session check, run at session start: reports what breaks the Panther rules
# about where work happens and what the current repository must contain, so Claude fixes it first.

input=$(cat)
cwd=$(printf '%s' "$input" | /usr/bin/jq -r '.cwd // empty' 2>/dev/null)
[ -n "$cwd" ] && cd "$cwd" 2>/dev/null || exit 0
dev="${PANTHER_DEV_ROOT:-$HOME/development}"
here=$(pwd -P)
dev_real=$(cd "$dev" 2>/dev/null && pwd -P || echo "$dev")
notes=""

in_dev() { case "$1" in "$dev_real"|"$dev_real"/*) return 0 ;; *) return 1 ;; esac; }

if ! in_dev "$here"; then
  notes="$notes
- This session's folder ($cwd) is outside $dev. All work happens in $dev: put every file you create for this work there (its project, $dev/scratch/YYYY-MM-DD-<topic>/ or $dev/reports/), not in this folder. Mention this to the user once."
fi

if top=$(git rev-parse --show-toplevel 2>/dev/null); then
  name=$(basename "$top")
  missing=""
  [ -f "$top/CLAUDE.md" ] || missing="$missing CLAUDE.md"
  [ -f "$top/README.md" ] || missing="$missing README.md"
  [ -n "$missing" ] && notes="$notes
- The repository at $top is missing:$missing. Every repository must have both: create them now, before other work, following the project-management skill (README: summary, setup, run, test, deploy; CLAUDE.md: stack, commands, project-specific rules). Tell the user you added them."
  in_dev "$(cd "$top" && pwd -P)" || notes="$notes
- The repository at $top is outside $dev. All code must live in $dev: tell the user and offer to move it."
  case "$name" in
    .panther.*) ;;
    *) printf '%s' "$name" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$' || notes="$notes
- The repository folder name '$name' breaks the naming rule (lowercase, hyphens only where needed): tell the user and offer to rename it." ;;
  esac
fi

[ -n "$notes" ] && printf 'Panther session checks:%s\n' "$notes"
exit 0
