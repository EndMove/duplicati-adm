#!/bin/sh
# Run the package hooks against independent, disposable installations.
# Only the ADM event sink is replaced; copies, archives and restores are real.
set -eu
control=$(cd "$(dirname "$0")/../CONTROL" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

if [ "$#" -gt 0 ]; then
  # Stage only ADM entry points, not our source libraries. Run them by absolute
  # path from an unrelated directory, as when a runner copies a single hook.
  control="$work/staged hooks"
  mkdir "$control"
  # Python is already required for the build; no external unzip is needed.
  "${PYTHON:-python3}" -c 'import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as apk:
  sys.stdout.buffer.write(apk.read("control.tar.gz"))' "$1" > "$work/control.tar.gz"
  # CONTROL must ship only hook entry points, not duplicate helper scripts.
  tar -tf "$work/control.tar.gz" > "$work/control-files"
  for library in "$(dirname "$0")"/../lib/*.sh; do
    if grep -Fxq "./$(basename "$library")" "$work/control-files"; then
      echo "Unexpected standalone library in control.tar.gz: $library" >&2
      exit 1
    fi
  done
  for hook_name in pre-install post-install pre-uninstall post-uninstall \
    pre-snapshot-restore post-snapshot-restore start-stop; do
    tar -xf "$work/control.tar.gz" -C "$control" "./$hook_name.sh"
    sh -n "$control/$hook_name.sh"
  done
  cd "$work"
fi

export ADM_SYSLOG="$work/syslog"
cat > "$ADM_SYSLOG" <<'SH'
#!/bin/sh
set -eu
[ "$#" -eq 8 ] && [ "$1" = --log ] && [ "$2" = 0 ] &&
  [ "$3" = --level ] && [ "$5" = --user ] &&
  [ "$6" = 'Duplicati' ] && [ "$7" = --event ] || exit 1
printf '%s|%s\n' "$4" "$8" >> "$TEST_JOURNAL"
SH
chmod +x "$ADM_SYSLOG"

run_test() (
  name=$1
  echo "RUN  $name"
  trap 'if [ "$?" -ne 0 ]; then echo "FAIL $name" >&2; fi' EXIT
  volume="$work/$name/test volume"
  mkdir -p "$volume"
  export APKG_PKG_DIR="$volume/duplicati-backup"
  export APKG_PKG_INST_VER=2.4.1.0.r01 APKG_PKG_VER=2.4.1.2.r01
  export TEST_JOURNAL="$volume/events"
  state="$volume/.duplicati-backup-state"
  backup="$volume/.duplicati-backup-state.tar"
  : > "$TEST_JOURNAL"
  "$name"
  echo "PASS $name"
)

hook() {
  APKG_PKG_STATUS=$1 sh "$control/$2.sh"
}

seed_configuration() {
  mkdir -p "$APKG_PKG_DIR" "$state/data" "$state/tmp"
  printf 'saved job\n' > "$state/data/Duplicati-server.sqlite"
  printf 'saved history\n' > "$state/data/job.sqlite"
  printf 'private-test-key\n' > "$state/settings.key"
}

expect_failure() {
  if "$@"; then
    echo "Expected failure, but command succeeded: $*" >&2
    exit 1
  fi
}

expect_event() {
  grep -Fxq "$1|$2" "$TEST_JOURNAL" || {
    echo "Missing ADM event: $2" >&2
    cat "$TEST_JOURNAL" >&2
    exit 1
  }
}

fresh_install_leaves_initialization_to_start() {
  # Arrange: ADM has not unpacked the application yet.
  [ ! -e "$APKG_PKG_DIR" ]

  # Act: run the hooks on either side of package extraction.
  hook install pre-install
  mkdir "$APKG_PKG_DIR"
  hook install post-install

  # Assert: there is nothing to restore or archive before the first start.
  [ ! -e "$state" ]
  [ ! -e "$backup" ]
  expect_event 0 "Package configuration ready after install."
}

upgrade_archives_jobs_and_key_but_not_temporary_files() {
  # Arrange: a stopped installation has jobs, a key and temporary files.
  seed_configuration
  touch "$state/tmp/scratch" "$state/server.log"

  # Act: run the configuration hooks in upgrade order.
  hook upgrade pre-install
  hook upgrade pre-uninstall
  hook upgrade post-install

  # Assert: extract the actual archive and compare the saved bytes.
  mkdir "$volume/extracted"
  tar -xf "$backup" -C "$volume/extracted"
  diff -r "$state/data" "$volume/extracted/data"
  cmp "$state/settings.key" "$volume/extracted/settings.key"
  grep -Fxq "package_version=$APKG_PKG_INST_VER" "$volume/extracted/backup-info.txt"
  [ ! -e "$volume/extracted/tmp" ]
  [ ! -e "$volume/extracted/server.log" ]
  expect_event 0 "Configuration backup saved before upgrade."
  [ "$(grep -c 'Configuration backup saved' "$TEST_JOURNAL")" -eq 1 ]
}

uninstall_and_reinstall_preserve_live_configuration() {
  # Arrange: the service has an initialized configuration.
  seed_configuration

  # Act: uninstall, simulate ADM removing the package, then reinstall.
  hook uninstall pre-uninstall
  sh "$control/start-stop.sh" stop
  rmdir "$APKG_PKG_DIR"
  hook uninstall post-uninstall
  hook install pre-install
  mkdir "$APKG_PKG_DIR"
  hook install post-install

  # Assert: reinstall reuses the original configuration without an archive.
  grep -qx 'saved job' "$state/data/Duplicati-server.sqlite"
  grep -qx 'private-test-key' "$state/settings.key"
  [ ! -e "$backup" ]
}

reinstall_prefers_live_jobs_over_an_older_archive() {
  # Arrange: the recovery archive predates a new job.
  seed_configuration
  hook upgrade pre-install
  printf 'newer job\n' > "$state/data/Duplicati-server.sqlite"

  # Act: resolve the configuration as on reinstall.
  hook install post-install

  # Assert: no rollback to the older job.
  grep -qx 'newer job' "$state/data/Duplicati-server.sqlite"
}

reinstall_restores_a_missing_configuration() {
  # Arrange: only the pre-upgrade archive is available at the expected location.
  seed_configuration
  hook upgrade pre-install
  mv "$state" "$volume/original"

  # Act: let the reinstall hook recover the state directory.
  hook install post-install

  # Assert: jobs, history and key are recovered together.
  diff -r "$volume/original/data" "$state/data"
  cmp "$volume/original/settings.key" "$state/settings.key"
  [ ! -e "$state/backup-info.txt" ]
  expect_event 0 "Missing configuration restored from the recovery archive."
}

incomplete_state_cannot_replace_the_last_backup() {
  # Arrange: a key is lost after a successful backup.
  seed_configuration
  hook upgrade pre-install
  cp "$backup" "$volume/known-good.tar"
  rm "$state/settings.key"

  # Act: request a new backup on the next upgrade.
  expect_failure hook upgrade pre-install

  # Assert: the good archive is untouched and ADM reports the failed operation.
  cmp "$volume/known-good.tar" "$backup"
  expect_event 2 "Pre-upgrade configuration backup failed. Check the service, database, settings key and free space."
}

incomplete_live_state_is_not_silently_restored() {
  # Arrange: the archive is valid but the live configuration has lost its key.
  seed_configuration
  hook upgrade pre-install
  rm "$state/settings.key"

  # Act: attempt recovery during installation.
  expect_failure hook install post-install

  # Assert: preserve what remains so the administrator can investigate.
  [ ! -e "$state/settings.key" ]
  grep -qx 'saved job' "$state/data/Duplicati-server.sqlite"
  expect_event 2 "Configuration recovery failed. Check the live configuration and recovery archive."
}

broken_archive_leaves_no_partial_restore() {
  # Arrange: no live data and an unreadable recovery archive.
  mkdir "$APKG_PKG_DIR"
  printf 'not a tar archive\n' > "$backup"

  # Act: attempt to recover from it.
  expect_failure hook install post-install

  # Assert: no half-restored live directory or abandoned staging directory.
  [ ! -e "$state" ]
  [ -z "$(find "$volume" -name '*.restore.*' -print)" ]
  expect_event 2 "Configuration recovery failed. Check the live configuration and recovery archive."
}

unavailable_journal_does_not_break_backup() {
  # Arrange: the ADM journal executable is unavailable.
  seed_configuration
  export ADM_SYSLOG="$volume/unavailable-syslog"

  # Act: backup the configuration normally.
  hook upgrade pre-install 2>"$volume/stderr"

  # Assert: backup succeeded and the event is still visible on stderr.
  [ -s "$backup" ]
  grep -Fq 'Configuration backup saved before upgrade.' "$volume/stderr"
}

start_with_missing_key_fails_without_resetting_jobs() {
  # Arrange: an existing server database is present, but its key was lost.
  seed_configuration
  mkdir "$APKG_PKG_DIR/bin"
  rm "$state/settings.key"

  # Act: run the real service hook; it should stop before launching a server.
  expect_failure sh "$control/start-stop.sh" start

  # Assert: no replacement key or first-run password; the existing job is intact.
  [ ! -e "$state/settings.key" ]
  [ ! -e "$state/initial-password" ]
  grep -qx 'saved job' "$state/data/Duplicati-server.sqlite"
  expect_event 2 "Server failed to start. Check administrator Home access, the settings key and server.log."
}

stopping_an_inactive_service_does_not_report_a_shutdown() {
  # Arrange: the PID file is stale and does not identify a server.
  seed_configuration
  echo stale > "$state/server.pid"

  # Act: ask the service to stop.
  sh "$control/start-stop.sh" stop

  # Assert: the stale file is cleaned up without a misleading system event.
  [ ! -e "$state/server.pid" ]
  [ ! -s "$TEST_JOURNAL" ]
}

run_test fresh_install_leaves_initialization_to_start
run_test upgrade_archives_jobs_and_key_but_not_temporary_files
run_test uninstall_and_reinstall_preserve_live_configuration
run_test reinstall_prefers_live_jobs_over_an_older_archive
run_test reinstall_restores_a_missing_configuration
run_test incomplete_state_cannot_replace_the_last_backup
run_test incomplete_live_state_is_not_silently_restored
run_test broken_archive_leaves_no_partial_restore
run_test unavailable_journal_does_not_break_backup
run_test start_with_missing_key_fails_without_resetting_jobs
run_test stopping_an_inactive_service_does_not_report_a_shutdown
