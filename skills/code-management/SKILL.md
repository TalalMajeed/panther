---
name: code-management
description: Panther rules for git, GitHub, branches, commits, pull requests, dependencies and secrets in code. Use when committing, branching, opening or reviewing pull requests, creating repositories, adding dependencies, handling API keys or .env files, or setting up CI.
---

# Code management

## Git and GitHub
- GitHub account: `TalalMajeed`. Remotes use SSH: `git@github.com:TalalMajeed/<repo>.git`.
- Fundamental rule: repository names are lowercase, with hyphens only where needed (`panther`, `wastify-ai`): no capitals, spaces, underscores or dots. The local folder in `~/development` has the same name.
- New repositories are private unless the user says otherwise.
- Fundamental rule: new repositories use `master` as the default branch (`git init -b master`; on GitHub, push `master` first). Existing repositories keep their current default branch unless the user asks. Work happens on branches named `feat/<short-topic>`, `fix/<short-topic>`, `chore/<short-topic>` or `docs/<short-topic>`.
- Never commit, push, force-push, merge, rebase shared branches or delete branches unless the user asks.

## Commits
- Conventional Commits: `type: short summary in the imperative`, types `feat`, `fix`, `chore`, `docs`, `refactor`, `test`, `perf`, `build`, `ci`.
- One logical change per commit. Summary line under 72 characters.
- Fundamental rule: never attribute Claude. No `Co-Authored-By: Claude ...` trailer, no "Generated with Claude Code" line, and no mention of Claude, Anthropic or AI in commit messages or pull requests. The Panther guard blocks commits that break this.
- Run the project's tests and linter before committing when they exist.

## Pull requests
- Title in the same Conventional Commits style.
- Description: what changed, why, how it was tested, screenshots for UI changes.
- Keep PRs small; split unrelated changes.
- No Claude or AI attribution in the title or description.

## Secrets
- Never hard-code secrets. Read them from environment variables.
- `.gitignore` always contains `.env` and `.env.*` with `!.env.example`.
- `.env.example` lists every variable with a placeholder, e.g. `OPENAI_API_KEY=replace-me`.
- Keep real values in the macOS Keychain or a password manager. Never paste them into chat, issues, PRs or logs.
- The Panther commit guard blocks commits that stage `.env` files, private keys or text that looks like a key. If it fires, unstage the file; never bypass it.
- If a secret reaches a commit or a remote, stop, tell the user, and recommend rotating it before cleaning history.

## Dependencies
- Prefer well-maintained packages; check the last release date and weekly downloads.
- Commit lock files (`package-lock.json`, `pnpm-lock.yaml`, `poetry.lock`, ...).
- Pin major versions; upgrade on a branch with tests passing.
