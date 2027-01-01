#!/bin/sh
set -eu
# On fresh installation ADM has not created APKG_PKG_DIR yet. On upgrade the previous installation is
# still there and its stop hook has already run
. "$(dirname "$0")/../lib/adm-log.sh"
adm_log 0 "Starting package pre-install ($APKG_PKG_STATUS)."
if [ "$APKG_PKG_STATUS" = upgrade ]; then
  . "$(dirname "$0")/../lib/config-backup.sh"
  adm_report_failure "Pre-upgrade configuration backup failed. Check the service, database, settings key and free space."
  backup_config
fi
