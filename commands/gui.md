---
description: Open or manage the Panther GUI, the worktree dashboard at http://localhost:4747
argument-hint: open | status | start | stop | restart | logs
---

Manage the Panther GUI, a read-only dashboard of every project and Panther worktree in `~/development`, served at http://localhost:4747 from this computer only.

Arguments: $ARGUMENTS

Run `${CLAUDE_PLUGIN_ROOT}/bin/panther-gui.sh` with the argument (default `open`):

- `open`: start it if needed and open it in the browser.
- `status`: whether it is running, and how it is kept alive.
- `start`: turn it on; it then starts at login and restarts if it stops.
- `stop`: stop it and keep it off until `start` is run.
- `restart`: restart it, for example after a Panther update.
- `logs`: show its recent log lines, if it is not answering.

Report the result in one or two sentences, with the address.
