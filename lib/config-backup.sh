#!/bin/sh
# Shared by lifecycle hooks. Resolve the real install volume, not /usr/local's symlink.
set -eu
umask 077
. "$(dirname "$0")/../lib/adm-log.sh"
package_home=$(cd "$APKG_PKG_DIR" && pwd -P) || {
  adm_log 2 "Cannot open the package directory for configuration recovery: $APKG_PKG_DIR"
  exit 1
}
state="$(dirname "$package_home")/.duplicati-backup-state"
backup="${state}.tar"
database=data/Duplicati-server.sqlite

backup_config() (
  # An installation that never initialized has no user configuration to save.
  if [ ! -e "$state/$database" ]; then
    if [ ! -d "$state/data" ] || [ -z "$(ls -A "$state/data")" ]; then
      return 0
    fi
  fi
  [ -s "$state/$database" ] && [ -s "$state/settings.key" ] || {
    echo "Incomplete Duplicati configuration. Keeping the previous backup." >&2
    exit 1
  }

  # ADM normally stops the service first. Verify quiescence even if its PID file was lost.
  for executable in /proc/[0-9]*/exe; do
    if [ "$(readlink "$executable" 2>/dev/null)" = "$package_home/bin/duplicati-server" ]; then
      echo "Stop Duplicati before backing up its databases." >&2
      exit 1
    fi
  done
  # Stage beside the final archive: an interrupted copy must not replace a good one.
  temporary=$(mktemp -d "$backup.XXXXXX")
  trap 'rm -rf "$temporary"' EXIT
  cp -al "$state/data" "$state/settings.key" "$temporary/"
  printf 'package_version=%s\n' "$APKG_PKG_INST_VER" > "$temporary/backup-info.txt"
  tar -cf "$temporary/config.tar" -C "$temporary" data settings.key backup-info.txt
  tar -tf "$temporary/config.tar" >/dev/null
  mv -f "$temporary/config.tar" "$backup"
  adm_log 0 "Configuration backup saved before $APKG_PKG_STATUS."
)

restore_config_if_missing() (
  if [ -e "$state" ]; then
    # Never overwrite a live or partially recovered database with an older one.
    if [ -f "$backup" ]; then
      [ -s "$state/$database" ] && [ -s "$state/settings.key" ] || {
        echo "Incomplete live configuration. The saved archive is still at $backup." >&2
        exit 1
      }
    fi
    return
  fi
  [ -f "$backup" ] || return 0
  temporary=$(mktemp -d "$state.restore.XXXXXX")
  trap 'rm -rf "$temporary"' EXIT
  tar -xf "$backup" -C "$temporary" data settings.key
  [ -s "$temporary/$database" ] && [ -s "$temporary/settings.key" ] || exit 1
  mv "$temporary" "$state"
  adm_log 0 "Missing configuration restored from the recovery archive."
)
