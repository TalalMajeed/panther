# Panther

A Claude Code plugin holding the owner's rules for projects, files, reports, code and worktrees.

## Layout
- `rules/core.md`: short rules loaded at every session start. Keep it brief; details go in skills.
- `skills/*/SKILL.md`: detailed rules, loaded on demand by their `description`.
- `commands/*.md`: slash commands (`/panther:<name>`).
- `hooks/hooks.json`: SessionStart (rules, stale worktrees, repo check) and PreToolUse guards.
- `gui/`: the dashboard (`server.py`, standard-library Python; `index.html`, one page). `bin/panther-gui.sh` installs it as a service from `~/.panther/gui`.
- `hooks/*.sh`, `bin/panther-worktree.sh`: bash scripts; they must run on macOS's bash 3.2 and need `git` and `jq`.

## Commands
- Validate: `claude plugin validate .`
- Test the worktree script against a scratch folder: `PANTHER_DEV_ROOT=<tmp> bin/panther-worktree.sh ...`
- Run the GUI against a test folder: `PANTHER_DEV_ROOT=<dir> python3 gui/server.py --port 4800`
- Test HTTPS without touching the real setup: `PANTHER_HOME=<tmp>` with a certificate made by the functions in `bin/panther-gui.sh`, then `python3 gui/server.py --port 4800 --https-port 4801`
- Test a hook: pipe a JSON event into it, e.g. `jq -n '{tool_name:"Bash",tool_input:{command:"git worktree add x"},cwd:"."}' | hooks/worktree-guard.sh`

## Releasing
Bump `version` in `.claude-plugin/plugin.json`, commit (no Claude attribution), push to `main`, then run `/plugin marketplace update panther` on each machine.

This repository predates the master-branch rule and keeps `main` as its default branch.
