---
name: project-management
description: Panther rules for creating, organizing and maintaining projects on this device. Use when starting a new project, creating or moving a project folder, setting up a repository, or when asked where a project should live or how it should be structured.
---

# Project management

## Where projects live
- Fundamental rule: all work happens in `~/development`, and every project lives in `~/development/<project-name>`, never anywhere else (Desktop, Documents, Downloads, temporary folders). Clone repositories there too.
- Group several related projects in one parent folder only when the user asks, e.g. `~/development/operify/<project>`.
- Fundamental rule: names are lowercase, with hyphens only where needed (`panther`, `wastify-ai`), and the folder name always matches the GitHub repository name. They describe the product, not the technology.

## Standard layout
```text
<project-name>/
├── README.md          what it is, how to run it, how to deploy it
├── CLAUDE.md          project-specific instructions for Claude
├── .gitignore         includes .env, .env.*, !.env.example, OS and build files
├── .env.example       every variable the project needs, with placeholder values
├── docs/
│   ├── reports/       dated reports (see the reports skill)
│   └── decisions/     short notes on important decisions, YYYY-MM-DD-<topic>.md
├── src/               source code (or the framework's own convention)
└── tests/             tests (or the framework's own convention)
```
Follow a framework's own layout (Next.js, Django, Flutter...) inside the project when it has one; the files above still sit at the root.

## README.md must cover
1. One-paragraph summary of the project.
2. Requirements and setup steps.
3. How to run, test and deploy.
4. Where the secrets come from (names only, never values).

## CLAUDE.md
Keep it short: the stack, commands to run/test/build, and any project rule that differs from Panther's.

## Starting a project
Prefer the `/panther:new-project` command, which builds this layout. Initialize git with `master` as the default branch (Panther fundamental rule), and create the GitHub repository (private by default) only when the user asks.

## Archiving
Finished or abandoned projects move to `~/development/_archive/<project-name>` rather than being deleted.
