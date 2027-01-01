#!/bin/sh
set -eu
# The new package now exists. Restore only if live state is missing. start-stop.sh handles first-run initialization
# when neither copy exists
. "$(dirname "$0")/../lib/config-backup.sh"
adm_report_failure "Configuration recovery failed. Check the live configuration and recovery archive."
restore_config_if_missing
adm_log 0 "Package configuration ready after $APKG_PKG_STATUS."
