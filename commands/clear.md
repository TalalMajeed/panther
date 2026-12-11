---
description: Remove every Panther worktree on this computer
---

Run a Panther clear, following the Panther worktrees skill.

1. Run the Panther worktree script (full path given at session start as "Panther worktree script"; it is `${CLAUDE_PLUGIN_ROOT}/bin/panther-worktree.sh`) with `clear`. This is a dry run that changes nothing.
2. Show the user the list: which worktrees will be removed, and which have unsaved work.
3. Ask for confirmation. Only after a clear yes, run `clear --confirm`.
4. If some worktrees were kept for unsaved work, show what they hold and ask whether to remove them anyway; only after a yes, run `clear --confirm --force`.
5. Report what was removed (folders, branches, database copies).
