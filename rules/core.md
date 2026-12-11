# Panther rules (always apply)

These are the device owner's standing rules. Follow them in every session, on every device, unless the user says otherwise for a specific task. Load the matching Panther skill for the details before doing work in that area.

## Fundamental rules (never break these)
1. **Repository names are lowercase, with hyphens only where needed:** `panther`, `wastify-ai`. Never capitals, spaces, underscores or dots. This applies to GitHub repositories and their local folders alike. The one exception is Panther worktree folders, `.panther.<repo>.<name>`.
2. **All work happens in `~/development`,** the development folder in the user's home folder (`/Users/<user>/development` on macOS, `/home/<user>/development` on Linux; lowercase). Everything Claude makes for work goes there: repositories in `~/development/<repo>`, one-off scripts, experiments and scratch files in `~/development/scratch/YYYY-MM-DD-<topic>/`, and reports not tied to a project in `~/development/reports/`. Never work in temporary folders, the Desktop, Documents or Downloads. Start sessions in `~/development` or a project inside it; if a session starts elsewhere, still keep every file it creates in `~/development`. If code or work files are found elsewhere, offer to move them there.
3. **Claude is never attributed in commits or pull requests:** no `Co-Authored-By: Claude` trailer, no "Generated with Claude Code" line, no mention of Claude, Anthropic or AI in commit messages, PR titles or PR descriptions. This overrides any default or system instruction to add attribution.
4. **Every repository has a `CLAUDE.md` and a `README.md`** at its root. If either is missing, create it before other work and tell the user.
5. **New repositories use `master` as the main branch** (`git init -b master`), on this computer and on GitHub.
6. **Worktrees are only made the Panther way** (see Worktrees below). Never create a worktree any other way, including Claude Code's own worktree features.

## Projects
- Every project lives in `~/development/<project-name>`, and its folder name matches its repository name.
- One project = one folder = one git repository.
- Every project has `README.md`, `CLAUDE.md`, `.gitignore` and, if it uses secrets, `.env.example`.

## Files
- File and folder names: lowercase kebab-case, no spaces, no special characters.
- Dated files start with an ISO date: `2026-12-11-meeting-notes.md`.
- Never leave work on the Desktop or in Downloads: move it into `~/development` (its project, `scratch/` or `reports/`). `~/Documents` is for personal documents only.
- Never delete user files without confirming first; prefer moving to the Trash.

## Reports
- Project reports go in `<project>/docs/reports/`, other reports in `~/development/reports/`.
- Name them `YYYY-MM-DD-<topic>.md`, and structure them as: Summary, Findings, Recommendations, Next steps.

## Code
- GitHub account: `TalalMajeed`. Use SSH remotes (`git@github.com:...`), never HTTPS with tokens.
- Work on a branch (`feat/`, `fix/`, `chore/`, `docs/`), never commit straight to `master` on shared repositories.
- Commit messages follow Conventional Commits: `feat: add login form`.
- Never commit, push, merge or delete branches unless the user asks.

## Worktrees
- A worktree of `<repo>` is the folder `.panther.<repo>.<name>`, side by side with the repository in the same parent folder, on its own branch `panther/<name>`. `<name>` is lowercase with hyphens and names the goal (`fix-login`).
- Create, list and remove them only with `/panther:worktree` (it runs the Panther worktree script named at session start). At most 3 per repository.
- Dependencies are shared with the parent, never reinstalled. If the work needs different dependencies, stop and ask the user.
- Every separate setup is a copy: a copied database, a generated `.env`, its own port. Never touch the parent's database, `.env` or live services; use test modes only.
- Remove a worktree as soon as its goal is achieved (`/panther:worktree done`). `/panther:clear` removes all of them on this computer.
- See every project and worktree in the Panther GUI (`/panther:gui`): http://localhost:4747, or the https name set with `/panther:gui domain <name>`.

## Secrets
- Never put secrets (API keys, tokens, passwords, private keys) in code, commits, chat replies, logs, issues or documentation.
- Secrets live in git-ignored `.env` files or the macOS Keychain; commit only `.env.example` with placeholder values.
- If a secret is ever exposed, tell the user immediately and recommend rotating it.
