#!/bin/sh
set -eu
# Upgrades already take their copy in pre-install.sh. For removal, this is the last hook before ADM deletes the package home
if [ "$APKG_PKG_STATUS" = uninstall ]; then
  . "$(dirname "$0")/../lib/config-backup.sh"
  adm_report_failure "Pre-uninstall configuration backup failed. Check the service, database, settings key and free space."
  backup_config
fi
