# Panther

Personal rules and guidelines for project, file, report and code management, for Claude Code on any device.

## What it does
- **Core rules every session:** a short rule set (`rules/core.md`) is loaded into every Claude Code session, so every agent and subagent follows it.
- **Skills** with the details, loaded when the work calls for them: `project-management`, `file-management`, `reports`, `code-management`.
- **Commands:** `/panther:new-project <name> [description]` creates a project with the standard layout; `/panther:audit` checks the current project against the rules.
- **Commit guard:** blocks commits and pull requests that attribute Claude, and commits whose staged changes include `.env` files, private keys or text that looks like an API key or token.

## Install
On any machine with Claude Code and an SSH key added to the `TalalMajeed` GitHub account (the repository is private):
```
/plugin marketplace add git@github.com:TalalMajeed/panther.git
/plugin install panther@panther
```
Keep the local copy in `~/Development/panther` (Panther fundamental rule).

## Update
After pushing changes, on each machine:
```
/plugin marketplace update panther
```

## Change the rules
Edit `rules/core.md` for the always-on rules and `skills/*/SKILL.md` for the details, bump `version` in `.claude-plugin/plugin.json`, then update the plugin.
