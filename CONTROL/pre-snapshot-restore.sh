#!/bin/sh
set -eu
# Keep the resume marker outside the volume being rolled back
control="$APKG_PKG_DIR/CONTROL"
. "$(dirname "$0")/../lib/adm-log.sh"
marker=/var/run/duplicati-backup.resume-after-restore
if sh "$control/start-stop.sh" status; then
  umask 077
  touch "$marker"
  sh "$control/start-stop.sh" stop
  adm_log 0 "Server paused for snapshot restoration."
fi
