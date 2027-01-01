#!/bin/sh
set -eu
umask 077
. "$(dirname "$0")/../lib/adm-log.sh"

home=$(cd "$APKG_PKG_DIR" && pwd -P) || {
  adm_log 2 "Cannot open the package directory for service control: $APKG_PKG_DIR"
  exit 1
}
server="$home/bin/duplicati-server"
# Keep private state on the installation volume, outside the replaced package.
state="$(dirname "$home")/.duplicati-backup-state"
pidfile="$state/server.pid"

publish_initial_password() (
  # ADM does not pass the installer account to the service. Deliver a private
  # first-run file to each local administrator's own Home, never to a share
  # Stage outside user-writable homes, rename without following destination links
  personal_homes=/volume1/home
  file=$(mktemp "$personal_homes/.duplicati-password.XXXXXX")
  trap 'rm -f "$file"' EXIT
  delivered=0
  for directory in "$personal_homes"/*; do
    [ -d "$directory" ] && [ ! -L "$directory" ] || continue
    account=${directory##*/}
    groups=$(id -Gn "$account" 2>/dev/null) || continue
    case " $groups " in
      *" administrators "*) ;;
      *) continue ;;
    esac
    cat "$state/initial-password" > "$file"
    printf '\n' >> "$file"
    chmod 600 "$file"
    chown "$(id -u "$account")" "$file"
    mv -fT "$file" "$directory/@Duplicati-Backup.txt"
    delivered=1
    file=$(mktemp "$personal_homes/.duplicati-password.XXXXXX")
  done
  if [ "$delivered" -eq 0 ]; then
    echo "No administrator Home found. Open your ADM Home and start Duplicati again." >&2
    exit 1
  fi
)

running() {
  # A stale PID may have been reassigned to another process. Check its executable
  [ -s "$pidfile" ] || return 1
  pid=$(cat "$pidfile")
  case "$pid" in ''|*[!0-9]*) return 1 ;; esac
  [ "$(readlink "/proc/$pid/exe")" = "$server" ]
}

case "${1:-}" in
  start)
    if running; then exit 0; fi
    adm_report_failure "Server failed to start. Check administrator Home access, the settings key and server.log."
    mkdir -p "$state/data" "$state/tmp"
    cd "$home/bin"
    # Generate once: an ADM update or restart must not rotate the DB key
    if [ ! -e "$state/settings.key" ]; then
      [ ! -f "$state/data/Duplicati-server.sqlite" ] || exit 1
      od -An -N32 -tx1 /dev/urandom | tr -d ' \n' > "$state/settings.key.tmp"
      [ "$(wc -c < "$state/settings.key.tmp")" -eq 64 ]
      mv "$state/settings.key.tmp" "$state/settings.key"
    fi
    SETTINGS_ENCRYPTION_KEY=$(cat "$state/settings.key")
    [ "${#SETTINGS_ENCRYPTION_KEY}" -eq 64 ]
    export SETTINGS_ENCRYPTION_KEY
    export TMPDIR="$state/tmp"
    if [ ! -f "$state/data/Duplicati-server.sqlite" ]; then
      if [ ! -s "$state/initial-password" ]; then
        od -An -N24 -tx1 /dev/urandom | tr -d ' \n' > "$state/initial-password.tmp"
        [ "$(wc -c < "$state/initial-password.tmp")" -eq 48 ]
        mv "$state/initial-password.tmp" "$state/initial-password"
      fi
      DUPLICATI__WEBSERVICE_PASSWORD=$(cat "$state/initial-password")
      [ "${#DUPLICATI__WEBSERVICE_PASSWORD}" -eq 48 ]
      export DUPLICATI__WEBSERVICE_PASSWORD
      publish_initial_password
      adm_log 0 "Initial sign-in file delivered to administrator Home folders."
      rm -f "$state/initial-password"
    fi
    "$server" --server-datafolder="$state/data" --webservice-port=3210 \
      --webservice-interface=any --webservice-allowed-hostnames="*" \
      >> "$state/server.log" 2>&1 < /dev/null &
    echo "$!" > "$pidfile"
    sleep 1
    running || { echo "Duplicati failed to start; see $state/server.log" >&2; exit 1; }
    adm_log 0 "Server started on port 3210."
    ;;
  stop)
    if running; then
      adm_report_failure "Server shutdown failed. Check server.log before retrying."
      kill -TERM "$pid"
      attempts=0
      while running; do
        [ "$attempts" -lt 60 ] || { echo "Duplicati is still stopping" >&2; exit 1; }
        sleep 1
        attempts=$((attempts + 1))
      done
      adm_log 0 "Server stopped."
    fi
    rm -f "$pidfile"
    ;;
  status) running ;;
  *) echo "Usage: $0 {start|stop|status}" >&2; exit 1 ;;
esac
