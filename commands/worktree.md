---
description: Create, list or remove Panther worktrees (.panther.<repo>.<name>)
argument-hint: new <repo> <name> "<goal>" | list | done <repo> <name>
---

Manage Panther worktrees, following the Panther worktrees skill.

Arguments: $ARGUMENTS

Run the Panther worktree script, whose full path was given at session start as "Panther worktree script" (it is `${CLAUDE_PLUGIN_ROOT}/bin/panther-worktree.sh`):

- `new <repo> <name> "<goal>"`: if the repository, name or goal is missing, ask for it first. The name must be lowercase with hyphens and describe the goal. Report what was created: folder, branch, port, shared dependencies and database copy.
- `list`: show every Panther worktree, its goal, age and whether it is safe to remove.
- `done <repo> <name>`: remove a finished worktree. If the script refuses (exit code 3) because of unsaved work, show the user exactly what would be lost and ask; rerun with `--force` only after they agree.

With no arguments, run `list`.
