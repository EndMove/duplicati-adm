#!/bin/sh
# ASUSTOR's system event log (0 = information, 2 = error)
adm_log() {
  if ! "${ADM_SYSLOG:-/usr/sbin/syslog}" --log 0 --level "$1" \
    --user "Duplicati" --event "$2" 2>/dev/null; then
    printf 'Duplicati: %s\n' "$2" >&2
  fi
}

# Report hook failures, including filesystem errors caught by `set -e`.
# The invoking shell retains its original exit status after the EXIT trap.
adm_report_failure() {
  adm_failure_message=$1
  trap 'if [ "$?" -ne 0 ]; then adm_log 2 "$adm_failure_message"; fi' EXIT
}
