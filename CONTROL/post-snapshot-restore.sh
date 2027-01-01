#!/bin/sh
set -eu
# An app that was disabled before the snapshot restore must stay stopped
marker=/var/run/duplicati-backup.resume-after-restore
if [ -f "$marker" ]; then
  control="$APKG_PKG_DIR/CONTROL"
  . "$(dirname "$0")/../lib/adm-log.sh"
  sh "$control/start-stop.sh" start
  rm -f "$marker"
  adm_log 0 "Server resumed after snapshot restoration."
fi
