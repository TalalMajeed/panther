#!/bin/bash
# Panther GUI service: keeps the worktree dashboard running at http://localhost:4747,
# and optionally at https://<name> (for example https://panther) on macOS.
#
#   panther-gui.sh ensure          install or update the service unless turned off (run at session start)
#   panther-gui.sh start|stop|restart|status|open|logs
#   panther-gui.sh domain <name>   serve https://<name> too (macOS; asks once for an admin password)
#   panther-gui.sh domain --remove undo the domain setup
#
# The GUI files are copied to ~/.panther/gui, a fixed path that survives plugin updates.
# Without a domain, macOS runs it with a LaunchAgent (starts at login) and Linux with a
# systemd user service. With a domain, a LaunchDaemon opens 127.0.0.1 ports 80, 443 and
# 4747 at boot and hands them to the server, which runs as the user, never as root.
#
# HTTPS uses a local certificate authority that can only sign for <name> (a critical name
# constraint), trusted in the user's login keychain (macOS asks for the password in its own dialog). Its key never leaves ~/.panther/tls. The
# server certificate is valid for 397 days and is renewed automatically at session start.

set -u
HERE="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${PANTHER_GUI_PORT:-4747}"
HOME_DIR="${PANTHER_HOME:-$HOME/.panther}"
APP="$HOME_DIR/gui"
OFF="$HOME_DIR/gui-off"
LOG="$HOME_DIR/gui.log"
TLS="$HOME_DIR/tls"
DOMAIN_FILE="$HOME_DIR/domain"
LABEL="com.panther.gui"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DAEMON="/Library/LaunchDaemons/$LABEL.plist"
UNIT="$HOME/.config/systemd/user/panther-gui.service"
CA_NAME="Panther Local CA"
NAME_RE='^[a-z0-9]+(-[a-z0-9]+)*$'
PY="$(command -v python3 || echo /usr/bin/python3)"

say() { printf '%s\n' "$*"; }
domain() { [ -f "$DOMAIN_FILE" ] && cat "$DOMAIN_FILE"; }
daemon_mode() { [ "$(uname -s)" = Darwin ] && [ -f "$DAEMON" ] && [ -f "$DOMAIN_FILE" ]; }
LOGIN_KC="$HOME/Library/Keychains/login.keychain-db"
answering() { curl -fsS -m 2 "http://127.0.0.1:$PORT/api/state" >/dev/null 2>&1; }
wait_up() { for _ in $(seq 1 24); do answering && return 0; sleep 0.5; done; return 1; }
url() { local d; d=$(domain); if [ -n "$d" ] && daemon_mode; then echo "https://$d"; else echo "http://localhost:$PORT"; fi; }

sync_files() { # copy the GUI into the fixed folder; prints "changed" when anything was updated
  mkdir -p "$APP"
  local changed=""
  for f in server.py index.html; do
    if ! cmp -s "$HERE/gui/$f" "$APP/$f"; then cp "$HERE/gui/$f" "$APP/$f" && changed=1; fi
  done
  [ -n "$changed" ] && echo changed
}

write_if_changed() { # path content -> prints "changed" when the file was rewritten
  if [ ! -f "$1" ] || [ "$(cat "$1")" != "$2" ]; then mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; echo changed; fi
}

# ---------- certificates ----------
make_ca() { # a CA that can only sign for one name and 127.0.0.1
  local name=$1
  mkdir -p "$TLS" && chmod 700 "$TLS"
  cat > "$TLS/ca.cnf" <<EOF
[req]
distinguished_name = dn
prompt = no
[dn]
CN = $CA_NAME
O = Panther
[v3_ca]
basicConstraints = critical,CA:TRUE,pathlen:0
keyUsage = critical,keyCertSign,cRLSign
nameConstraints = critical,permitted;DNS:$name,permitted;IP:127.0.0.1/255.255.255.255
subjectKeyIdentifier = hash
EOF
  (umask 077; openssl req -x509 -new -nodes -newkey rsa:2048 -sha256 -days 3650 \
    -keyout "$TLS/ca.key" -out "$TLS/ca.pem" -config "$TLS/ca.cnf" -extensions v3_ca 2>/dev/null) || return 1
  echo "$name" > "$TLS/ca.name"
}

make_leaf() { # the server certificate for <name>, 397 days
  local name=$1
  cat > "$TLS/leaf.ext" <<EOF
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature,keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = DNS:$name
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid
EOF
  (umask 077
   openssl req -new -nodes -newkey rsa:2048 -sha256 -subj "/CN=$name" \
     -keyout "$TLS/$name-key.pem" -out "$TLS/$name.csr" 2>/dev/null &&
   openssl x509 -req -in "$TLS/$name.csr" -CA "$TLS/ca.pem" -CAkey "$TLS/ca.key" \
     -set_serial "0x$(openssl rand -hex 16)" -days 397 -sha256 -extfile "$TLS/leaf.ext" \
     -out "$TLS/$name.pem" 2>/dev/null) || return 1
  rm -f "$TLS/$name.csr"
}

renew_if_needed() { # prints "changed" when the server certificate was reissued
  local d; d=$(domain); [ -n "$d" ] && [ -f "$TLS/ca.key" ] || return 0
  if [ ! -f "$TLS/$d.pem" ] || ! openssl x509 -checkend 2592000 -noout -in "$TLS/$d.pem" >/dev/null 2>&1; then
    make_leaf "$d" && echo changed
  fi
}

# ---------- service: LaunchAgent / systemd / fallback ----------
mac_agent_install() {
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

mac_agent_remove() { launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null; rm -f "$PLIST"; }

daemon_plist() { # the LaunchDaemon: root opens the ports, the server runs as this user
  local py; py="$(xcrun -f python3 2>/dev/null || echo "$PY")"
  cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>UserName</key><string>$(id -un)</string>
  <key>GroupName</key><string>$(id -gn)</string>
  <key>ProgramArguments</key>
  <array><string>$py</string><string>$APP/server.py</string><string>--port</string><string>$PORT</string></array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>HOME</key><string>$HOME</string>
    <key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
  <key>Sockets</key>
  <dict>
    <key>app</key><dict><key>SockNodeName</key><string>127.0.0.1</string><key>SockServiceName</key><string>$PORT</string><key>SockFamily</key><string>IPv4</string></dict>
    <key>https</key><dict><key>SockNodeName</key><string>127.0.0.1</string><key>SockServiceName</key><string>443</string><key>SockFamily</key><string>IPv4</string></dict>
    <key>http</key><dict><key>SockNodeName</key><string>127.0.0.1</string><key>SockServiceName</key><string>80</string><key>SockFamily</key><string>IPv4</string></dict>
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>10</integer>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
EOF
}

admin() { # run a shell command as root through the macOS password dialog
  local esc=${1//\\/\\\\}; esc=${esc//\"/\\\"}
  osascript -e "do shell script \"$esc\" with administrator privileges" >/dev/null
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

fallback_install() {
  [ -n "$1" ] && pkill -f "$APP/server.py" 2>/dev/null
  answering || nohup "$PY" "$APP/server.py" --port "$PORT" >>"$LOG" 2>&1 &
}

install() {
  local changed
  changed="$(sync_files)$(renew_if_needed)"
  if daemon_mode; then
    # The LaunchDaemon keeps it alive; restarting is just ending the process (it runs as this user).
    launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1 && mac_agent_remove
    [ -n "$changed" ] && pkill -f "$APP/server.py" 2>/dev/null
    return 0
  fi
  case "$(uname -s)" in
    Darwin) mac_agent_install "$changed" ;;
    Linux) if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then linux_install "$changed"; else fallback_install "$changed"; fi ;;
    *) fallback_install "$changed" ;;
  esac
}

uninstall() {
  case "$(uname -s)" in
    Darwin) mac_agent_remove; daemon_mode && admin "launchctl bootout system/$LABEL 2>/dev/null; true" ;;
    Linux) systemctl --user disable --now panther-gui.service >/dev/null 2>&1; rm -f "$UNIT"; systemctl --user daemon-reload 2>/dev/null ;;
  esac
  pkill -f "$APP/server.py" 2>/dev/null
  return 0
}

# ---------- domain ----------
domain_setup() {
  local name=$1 tmp
  [ "$(uname -s)" = Darwin ] || { say "A local https name is only set up automatically on macOS."; exit 1; }
  printf '%s' "$name" | grep -Eq "$NAME_RE" || { say "Name must be lowercase letters, digits and hyphens, like panther."; exit 1; }
  mkdir -p "$HOME_DIR"; sync_files >/dev/null
  if [ ! -f "$TLS/ca.key" ] || [ "$(cat "$TLS/ca.name" 2>/dev/null)" != "$name" ]; then make_ca "$name" || { say "Could not create the certificate authority."; exit 1; }; fi
  make_leaf "$name" || { say "Could not create the certificate."; exit 1; }
  echo "$name" > "$DOMAIN_FILE"
  tmp="$TLS/$LABEL.plist"; daemon_plist > "$tmp"; plutil -lint "$tmp" >/dev/null || { say "Generated service file is invalid."; exit 1; }

  # 1. Trust, as this user: macOS shows its own password dialog (it refuses this from a root script).
  say "Step 1 of 2: macOS will ask for your password to trust the Panther certificate authority (it can only sign for '$name')."
  while security delete-certificate -c "$CA_NAME" -t "$LOGIN_KC" >/dev/null 2>&1; do :; done
  if ! security add-trusted-cert -r trustRoot -p ssl -k "$LOGIN_KC" "$TLS/ca.pem"; then
    say "Certificate trust was cancelled; nothing else was changed."; exit 1
  fi

  # 2. As root: the name in /etc/hosts and the boot service that opens ports 80 and 443. Installing the service is last.
  echo "$name" > "$DOMAIN_FILE"
  mac_agent_remove; pkill -f "$APP/server.py" 2>/dev/null
  say "Step 2 of 2: macOS will ask for an administrator password to add '$name' to /etc/hosts and install the boot service."
  if ! admin "set -e
launchctl bootout system/$LABEL 2>/dev/null || true
sed -i '' '/# panther-gui\$/d' /etc/hosts
printf '127.0.0.1 %s # panther-gui\\n' '$name' >> /etc/hosts
while security delete-certificate -c '$CA_NAME' /Library/Keychains/System.keychain >/dev/null 2>&1; do :; done
dscacheutil -flushcache; killall -HUP mDNSResponder 2>/dev/null || true
install -m 644 -o root -g wheel '$tmp' '$DAEMON'
launchctl bootstrap system '$DAEMON' || { rm -f '$DAEMON'; exit 1; }"; then
    say "Setup was cancelled or failed; going back to http://localhost:$PORT."
    rm -f "$DOMAIN_FILE"; mac_agent_install changed; exit 1
  fi
  rm -f "$tmp"
  if wait_up && curl -fsS -m 3 --cacert "$TLS/ca.pem" "https://$name/api/state" >/dev/null 2>&1; then
    say "Panther GUI is at https://$name (http://$name redirects there; http://localhost:$PORT still works). It now starts at boot."
  else
    say "The service is installed but https://$name is not answering yet. Log: $LOG"; exit 1
  fi
}

domain_remove() {
  [ "$(uname -s)" = Darwin ] || { rm -f "$DOMAIN_FILE"; exit 0; }
  say "macOS will ask for an administrator password to remove the name from /etc/hosts and the boot service, then for your password to remove the certificate trust."
  admin "launchctl bootout system/$LABEL 2>/dev/null || true
rm -f '$DAEMON'
sed -i '' '/# panther-gui\$/d' /etc/hosts
while security delete-certificate -c '$CA_NAME' /Library/Keychains/System.keychain >/dev/null 2>&1; do :; done
dscacheutil -flushcache; killall -HUP mDNSResponder 2>/dev/null || true" || { say "Cancelled."; exit 1; }
  while security delete-certificate -c "$CA_NAME" -t "$LOGIN_KC" >/dev/null 2>&1; do :; done
  rm -f "$DOMAIN_FILE"; rm -rf "$TLS"
  install; wait_up && say "Removed. Panther GUI is back at http://localhost:$PORT."
}

# ---------- commands ----------
case "${1:-status}" in
  ensure)
    [ -f "$OFF" ] && exit 0
    install >/dev/null 2>&1
    exit 0 ;;
  start)
    mkdir -p "$HOME_DIR"; rm -f "$OFF"
    daemon_mode && ! launchctl print "system/$LABEL" >/dev/null 2>&1 && admin "launchctl bootstrap system '$DAEMON'"
    install
    if wait_up; then say "Panther GUI is running at $(url)."; else say "Panther GUI did not answer. Log: $LOG"; exit 1; fi ;;
  stop)
    mkdir -p "$HOME_DIR"; touch "$OFF"; uninstall
    say "Panther GUI stopped and turned off. Run start to turn it back on." ;;
  restart)
    rm -f "$OFF"
    if daemon_mode; then sync_files >/dev/null; renew_if_needed >/dev/null; pkill -f "$APP/server.py"; sleep 1; else uninstall; install; fi
    if wait_up; then say "Panther GUI restarted at $(url)."; else say "Panther GUI did not answer. Log: $LOG"; exit 1; fi ;;
  status)
    [ -f "$OFF" ] && say "Panther GUI is turned off (run start to turn it on)."
    if answering; then say "Panther GUI is running at $(url)"; else say "Panther GUI is not answering on port $PORT"; fi
    if daemon_mode; then say "Service: LaunchDaemon $LABEL (starts at boot, runs as $(id -un)); name: https://$(domain)"
      [ -f "$TLS/$(domain).pem" ] && say "Certificate: $(openssl x509 -enddate -noout -in "$TLS/$(domain).pem" | cut -d= -f2) (renewed automatically)"
    else case "$(uname -s)" in
      Darwin) launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1 && say "Service: LaunchAgent $LABEL (starts at login)" || say "Service: not installed" ;;
      Linux) systemctl --user is-enabled panther-gui.service >/dev/null 2>&1 && say "Service: systemd user service panther-gui" || say "Service: not installed" ;;
    esac; fi
    say "Files: $APP  Log: $LOG" ;;
  open)
    answering || "$0" start >/dev/null
    u=$(url); if command -v open >/dev/null 2>&1; then open "$u"; elif command -v xdg-open >/dev/null 2>&1; then xdg-open "$u"; else say "$u"; fi ;;
  logs)
    tail -n 40 "$LOG" 2>/dev/null || say "No log yet." ;;
  domain)
    case "${2:-}" in
      "") d=$(domain); [ -n "$d" ] && say "https://$d" || say "No local name set. Use: domain <name>" ;;
      --remove) domain_remove ;;
      *) domain_setup "$2" ;;
    esac ;;
  *)
    say "usage: panther-gui.sh ensure|start|stop|restart|status|open|logs|domain [<name>|--remove]"; exit 1 ;;
esac
