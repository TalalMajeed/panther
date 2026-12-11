#!/bin/bash
# Panther worktree guard. Worktrees are only made with the Panther worktree script,
# and dependencies are never installed inside a worktree (they are shared with the parent).
# Exit 2 blocks the tool call and shows the reason to Claude.

input=$(cat)
tool=$(printf '%s' "$input" | /usr/bin/jq -r '.tool_name // empty' 2>/dev/null)

block() {
  printf 'Panther blocked this: %s\n' "$1" >&2
  exit 2
}

USE='Panther worktrees are the only allowed kind. Use /panther:worktree new <repo> <name> "<goal>", which creates .panther.<repo>.<name> beside the repository.'

case "$tool" in
  EnterWorktree)
    block "Claude Code's own worktrees are not allowed. $USE" ;;
  Agent|Task)
    [ "$(printf '%s' "$input" | /usr/bin/jq -r '.tool_input.isolation // empty')" = worktree ] &&
      block "agents may not run in their own worktree. Run the agent without isolation, or create a Panther worktree first and point the agent at it. $USE"
    exit 0 ;;
  Bash) ;;
  *) exit 0 ;;
esac

command=$(printf '%s' "$input" | /usr/bin/jq -r '.tool_input.command // empty')
cwd=$(printf '%s' "$input" | /usr/bin/jq -r '.cwd // empty')

# Rule 5: no worktree other than Panther's.
printf '%s' "$command" | grep -Eq '(^|[;&|[:space:]])git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+worktree[[:space:]]+add([[:space:]]|$)' &&
  block "creating a worktree directly with git. $USE"

# Rule 1: no dependency installs inside a Panther worktree.
in_wt=0
case "$cwd" in */.panther.*) in_wt=1 ;; esac
printf '%s' "$command" | grep -q '/\.panther\.' && in_wt=1
if [ "$in_wt" = 1 ]; then
  S='(^|[;&|(`[:space:]])'
  E='([[:space:]]|$|[;&|)])'
  if printf '%s' "$command" | grep -Eq "${S}(npm|pnpm|bun)[[:space:]]+(install|i|ci|add|update|upgrade)${E}|${S}yarn(${E}|[[:space:]]+(install|add|upgrade)${E})|${S}(pip3?|python3?[[:space:]]+-m[[:space:]]+pip|uv[[:space:]]+pip)[[:space:]]+install${E}|${S}uv[[:space:]]+(sync|add)${E}|${S}poetry[[:space:]]+(install|add|update)${E}|${S}bundle[[:space:]]+(install|update)${E}|${S}composer[[:space:]]+(install|require|update)${E}|${S}go[[:space:]]+(get|mod[[:space:]]+download)${E}"; then
    block "installing dependencies inside a Panther worktree. Worktrees share the parent repository's installed dependencies. If this work needs different dependencies, stop and ask the user how to proceed."
  fi
fi
exit 0
