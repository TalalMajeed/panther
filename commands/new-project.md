---
description: Create a new project in ~/development with the Panther layout
argument-hint: <project-name> [short description]
---

Create a new project following the Panther project-management skill.

Arguments: $ARGUMENTS

1. Turn the first argument into a lowercase name with hyphens only where needed (Panther fundamental rule); it is used for both the folder and any GitHub repository. If no name was given, ask for one and stop.
2. If `~/development/<name>` already exists, stop and tell the user.
3. Create the standard layout: `README.md` (with the description, if given), `CLAUDE.md`, `.gitignore` (with `.env`, `.env.*`, `!.env.example`, `.DS_Store`, `node_modules/`, build output), `.env.example`, `docs/reports/`, `docs/decisions/`.
4. Run `git init -b master` in the folder (Panther fundamental rule). Do not commit, and do not create a GitHub repository unless the user asks.
5. Show the created tree and suggest the next step.
