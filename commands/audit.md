---
description: Check the current project against the Panther rules
---

Audit the project in the current working directory against the Panther rules (core rules plus the project-management, file-management, reports and code-management skills). Change nothing.

Check:
1. Fundamental rules: the project is inside `~/Development`, and its folder and GitHub repository names are lowercase with hyphens only where needed and match each other.
2. Required files: README.md (with setup, run and deploy sections), CLAUDE.md, .gitignore, .env.example when env variables are used.
3. `.gitignore` covers `.env`, `.env.*`, `.DS_Store` and build output; no `.env`, key or credential files are tracked by git (`git ls-files`).
4. File and folder naming: kebab-case, ISO-dated reports in `docs/reports/`.
5. Git: current branch, whether the default branch (`master` for repositories made under Panther) has direct commits, remote uses SSH, recent commit messages follow Conventional Commits.
6. Possible hard-coded secrets in tracked files (report the file and line, never the value).

Report as a table: rule, status (pass / fail / n/a), details. End with the fixes in priority order, and offer to make them.
