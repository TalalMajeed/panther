# Panther

Personal rules and guidelines for project, file, report and code management, for Claude Code on any device.

## What it does
- **Core rules every session:** a short rule set (`rules/core.md`) is loaded into every Claude Code session, so every agent and subagent follows it.
- **Skills** with the details, loaded when the work calls for them: `project-management`, `file-management`, `reports`, `code-management`, `worktrees`.
- **Commands:** `/panther:new-project <name> [description]` creates a project with the standard layout; `/panther:audit` checks the current project against the rules; `/panther:worktree new|list|done` manages worktrees; `/panther:clear` removes every Panther worktree on the computer; `/panther:gui` opens the dashboard.
- **Worktrees:** `.panther.<repo>.<name>` beside the repository, sharing dependencies, with copied databases and a generated `.env`; other kinds of worktree are blocked.
- **GUI:** a dashboard of every project and worktree at http://localhost:4747: block diagrams of each repository, its worktrees and shared dependencies, plus storage, with project, status and sort filters. `/panther:gui` opens or manages it.
- **Repository check:** at session start, flags a repository missing `CLAUDE.md` or `README.md`, outside `~/development`, or badly named, and reminds Claude when a session starts outside `~/development`.
- **Commit guard:** blocks commits and pull requests that attribute Claude, and commits whose staged changes include `.env` files, private keys or text that looks like an API key or token.

## Install
On any machine with Claude Code, in a session:
```
/plugin marketplace add TalalMajeed/panther
/plugin install panther@panther
```
Or from a terminal: `claude plugin marketplace add TalalMajeed/panther`, then `claude plugin install panther@panther`. The next session loads the rules and hooks and starts the GUI.

To work on Panther itself, clone it into `~/development/panther` (Panther fundamental rule): `git clone git@github.com:TalalMajeed/panther.git ~/development/panther`.

## Update
After pushing changes, on each machine:
```
/plugin marketplace update panther
```

## Change the rules
Edit `rules/core.md` for the always-on rules and `skills/*/SKILL.md` for the details, bump `version` in `.claude-plugin/plugin.json`, then update the plugin.

## GUI
Panther keeps a small dashboard running at http://localhost:4747, reachable only from this computer. It needs only `python3` (included with the macOS Command Line Tools).

- At each Claude Code session start, Panther copies the GUI to `~/.panther/gui` and makes sure its service is installed: a LaunchAgent (`com.panther.gui`) on macOS, a systemd user service (`panther-gui`) on Linux. It then starts at login and restarts if it stops.
- `/panther:gui stop` turns it off and keeps it off; `/panther:gui start` turns it back on.
- After a Panther update, the next session copies the new files and restarts it.
- Logs: `~/.panther/gui.log`.

### A local https name (macOS)
`/panther:gui domain panther` serves the dashboard at https://panther as well. macOS asks for your password twice:

1. To trust a local certificate authority, created in `~/.panther/tls`, that can only sign for that one name (a critical name constraint), so it cannot be used to impersonate any other site.
2. To add the name to `/etc/hosts` and install a LaunchDaemon (`/Library/LaunchDaemons/com.panther.gui.plist`) that opens 127.0.0.1 ports 80 and 443 at boot and hands them to the dashboard, which keeps running as you, not as root. http://panther redirects to https, and http://localhost:4747 keeps working.

The certificate is renewed automatically at session start before it expires. `/panther:gui domain --remove` undoes all of it.
