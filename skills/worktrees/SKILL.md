---
name: worktrees
description: Panther rules for git worktrees. Use whenever parallel or isolated work on a repository is wanted, a worktree is mentioned, work happens inside a .panther.* folder, or a worktree's goal is achieved and it should be removed.
---

# Worktrees

Panther worktrees are the only worktrees allowed on this computer. They are built for speed: nothing is reinstalled, nothing of the parent is touched, and everything is removed when the goal is met.

## The shape of a worktree
For a repository `~/Development/datacode`, a worktree named `fix-login` is:
```text
~/Development/
├── datacode/                       the repository (parent)
└── .panther.datacode.fix-login/    the worktree, side by side, on branch panther/fix-login
    ├── .panther-worktree.json      marker: repo, branch, goal, created, port, database copy
    ├── .env                        generated from .env.example, never copied from the parent
    └── node_modules -> ../datacode/node_modules   shared, not reinstalled
```
- The folder is hidden (leading dot), always beside its repository, named `.panther.<repo>.<name>`.
- `<name>` is lowercase with hyphens and names the goal: `fix-login`, `export-csv`.
- At most 3 worktrees per repository.

## The only operations
Run the Panther worktree script (its full path is given at session start as "Panther worktree script"):

| Operation | Command |
| --- | --- |
| Create | `panther-worktree.sh new <repo> <name> "<goal>"` |
| See all | `panther-worktree.sh list` |
| Remove one | `panther-worktree.sh done <repo> <name>` |
| Remove all | `panther-worktree.sh clear` (dry run), then `clear --confirm` |

Never run `git worktree add` yourself, and never use Claude Code's own worktree features (EnterWorktree, agents with worktree isolation): the Panther guard blocks them. `<repo>` may be a name in `~/Development` or a path.

## What creation does
1. Creates the worktree on a new branch `panther/<name>` from the parent's current commit.
2. Initializes submodules and pulls Git LFS files, if the repository uses them.
3. **Shares dependencies:** links `node_modules` (every level), `.venv`/`venv` and PHP `vendor` to the parent's folders.
4. **Generates `.env`** from `.env.example`, with its own `PORT` (parent's port + 1, + 2...).
5. **Copies databases:** a local Postgres database is copied to `<db>_panther_<name>` (instant `TEMPLATE` copy, or dump and restore when the parent is in use); SQLite files are cloned. A remote database is never used: `DATABASE_URL` stays a placeholder.
6. For Python, puts the worktree on `PYTHONPATH`, so code imported through the shared environment is the worktree's, not the parent's.
7. Writes the marker file, which makes every worktree identifiable.

## Working in a worktree
- Work, run and test inside the worktree folder. Start servers on the worktree's `PORT`.
- **Never install dependencies in a worktree** (the guard blocks `npm install`, `pip install`, `uv sync` and similar). If the change needs a different dependency set, stop and ask the user how to proceed: usually, the dependency change is made in the parent first.
- Build output (`.next`, `dist`, `target`, caches) is the worktree's own; never link it to the parent.
- Never read from or write to the parent's `.env`, database or live services. Outside services run in test mode with test keys only, after asking the user.
- Commit on the worktree's branch `panther/<name>` only when the user asks; no Claude attribution.

## Finishing
- Once the goal is achieved (merged, pushed, or the user says it is done), remove the worktree with `done`. Do not leave finished worktrees behind.
- `done` refuses (exit code 3) when there are uncommitted changes or commits that are neither merged into the base branch nor pushed. Show the user what would be lost, and rerun with `--force` only after they agree.
- Removal also deletes the branch `panther/<name>` and the database copy, and unlinks the shared folders first so the parent's copies are never touched.

## Panther clear
When the user asks for a Panther clear (`/panther:clear`), run `clear` as a dry run, show the list, and after the user confirms run `clear --confirm`. Worktrees with unsaved work are kept unless the user agrees to lose them (`clear --confirm --force`).

## Reminders
At session start, Panther lists worktrees older than 7 days. Mention them to the user and offer to finish or remove each one.
