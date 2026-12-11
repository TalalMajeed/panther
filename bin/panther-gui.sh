#!/bin/bash
# Panther GUI service: keeps the worktree dashboard running at http://localhost:4747.
#
#   panther-gui.sh ensure    install or update the service unless turned off (run at session start)
#   panther-gui.sh start     turn the service on and start it
#   panther-gui.sh stop      stop it and keep it off until start is run again
#   panther-gui.sh restart   restart it
#   panther-gui.sh status    show whether it is installed, running and answering
#   panther-gui.sh open      open the dashboard in the default browser
#   panther-gui.sh logs      show the last lines of its log
#
# The GUI files are copied to ~/.panther/gui, a fixed path that survives plugin updates
# (each plugin version lives in its own folder). macOS runs it with a LaunchAgent that starts
# at login and restarts it if it stops; Linux uses a systemd user service.

set -u
HERE="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${PANTHER_GUI_PORT:-4747}"
HOME_DIR="$HOME/.panther"
APP="$HOME_DIR/gui"
OFF="$HOME_DIR/gui-off"
LOG="$HOME_DIR/gui.log"
LABEL="com.panther.gui"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
UNIT="$HOME/.config/systemd/user/panther-gui.service"
PY="$(command -v python3 || echo /usr/bin/python3)"
URL="http://localhost:$PORT"

say() { printf '%s\n' "$*"; }

sync_files() { # copy the GUI into the fixed folder; prints "changed" when anything was updated
  mkdir -p "$APP"
  local changed=""
  for f in server.py index.html; do
    if ! cmp -s "$HERE/gui/$f" "$APP/$f"; then cp "$HERE/gui/$f" "$APP/$f" && changed=1; fi
  done
  [ -n "$changed" ] && echo changed
}

answering() { curl -fsS -m 2 "http://127.0.0.1:$PORT/api/state" >/dev/null 2>&1; }

write_if_changed() { # path content -> prints "changed" when the file was rewritten
  if [ ! -f "$1" ] || [ "$(cat "$1")" != "$2" ]; then mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; echo changed; fi
}

mac_install() {
  local plist changed loaded=1
  plist=$(cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>$PY</string><string>$APP/server.py</string><string>--port</string><string>$PORT</string></array>
  <key>EnvironmentVariables</key>
  <dict><key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>10</integer>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
EOF
)
  changed="$(write_if_changed "$PLIST" "$plist")$1"
  launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || loaded=0
  if [ "$loaded" = 0 ]; then
    launchctl bootstrap "gui/$(id -u)" "$PLIST"
  elif [ -n "$changed" ]; then
    launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
    launchctl bootstrap "gui/$(id -u)" "$PLIST"
  fi
}

linux_install() {
  local changed
  changed="$(write_if_changed "$UNIT" "[Unit]
Description=Panther GUI (worktree dashboard)

[Service]
ExecStart=$PY $APP/server.py --port $PORT
Restart=always
RestartSec=10

[Install]
WantedBy=default.target")$1"
  systemctl --user daemon-reload
  systemctl --user enable --now panther-gui.service >/dev/null 2>&1
  [ -n "$changed" ] && systemctl --user restart panther-gui.service
}

fallback_install() { # no service manager: start it in the background if it is not answering
  [ -n "$1" ] && pkill -f "$APP/server.py" 2>/dev/null
  answering || nohup "$PY" "$APP/server.py" --port "$PORT" >>"$LOG" 2>&1 &
}

install() {
  local changed
  changed="$(sync_files)"
  case "$(uname -s)" in
    Darwin) mac_install "$changed" ;;
    Linux) if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then linux_install "$changed"; else fallback_install "$changed"; fi ;;
    *) fallback_install "$changed" ;;
  esac
}

uninstall() {
  case "$(uname -s)" in
    Darwin) launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null; rm -f "$PLIST" ;;
    Linux) systemctl --user disable --now panther-gui.service >/dev/null 2>&1; rm -f "$UNIT"; systemctl --user daemon-reload 2>/dev/null ;;
  esac
  pkill -f "$APP/server.py" 2>/dev/null
  return 0
}

wait_up() { for _ in 1 2 3 4 5 6 7 8 9 10; do answering && return 0; sleep 0.5; done; return 1; }

case "${1:-status}" in
  ensure)
    [ -f "$OFF" ] && exit 0
    install >/dev/null 2>&1
    exit 0 ;;
  start)
    mkdir -p "$HOME_DIR"; rm -f "$OFF"; install
    if wait_up; then say "Panther GUI is running at $URL (starts at login, restarts if it stops)."; else say "Panther GUI did not answer on port $PORT. Log: $LOG"; exit 1; fi ;;
  stop)
    mkdir -p "$HOME_DIR"; touch "$OFF"; uninstall
    say "Panther GUI stopped and turned off. Run start to turn it back on." ;;
  restart)
    uninstall; rm -f "$OFF"; install
    if wait_up; then say "Panther GUI restarted at $URL."; else say "Panther GUI did not answer on port $PORT. Log: $LOG"; exit 1; fi ;;
  status)
    if [ -f "$OFF" ]; then say "Panther GUI is turned off (run start to turn it on)."; fi
    if answering; then say "Panther GUI is running at $URL"; else say "Panther GUI is not answering on port $PORT"; fi
    case "$(uname -s)" in
      Darwin) launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1 && say "Service: LaunchAgent $LABEL (starts at login)" || say "Service: not installed" ;;
      Linux) systemctl --user is-enabled panther-gui.service >/dev/null 2>&1 && say "Service: systemd user service panther-gui" || say "Service: not installed" ;;
    esac
    say "Files: $APP  Log: $LOG" ;;
  open)
    answering || "$0" start >/dev/null
    if command -v open >/dev/null 2>&1; then open "$URL"; elif command -v xdg-open >/dev/null 2>&1; then xdg-open "$URL"; else say "$URL"; fi ;;
  logs)
    tail -n 40 "$LOG" 2>/dev/null || say "No log yet." ;;
  *)
    say "usage: panther-gui.sh ensure|start|stop|restart|status|open|logs"; exit 1 ;;
esac
