# App Central lifecycle

ADM runs the hooks below for the `duplicati-backup` package.

# What survives removal?

| Location beside the package on the installation volume | Contents                                                                                                                        |
|--------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------|
| `.duplicati-backup-state/data/`                        | Live server configuration, jobs and local backup databases stored there by Duplicati                                            |
| `.duplicati-backup-state/settings.key`                 | Key needed to read the encrypted settings                                                                                       |
| `.duplicati-backup-state.tar`                          | Last pre-upgrade copy of `data/` and `settings.key`; `backup-info.txt` records the installed package version before the upgrade |

`lib/config-backup.sh` is a helper used by the hooks, not an additional ADM event. It creates a private temporary archive, checks that it can be read, then renames it into place. A failed copy returns an error and leaves the previous archive intact. No archive is made for an app that has never initialized its database.

- **Reinstall on the same volume:** the existing jobs, password and settings key take precedence. If the entire live folder is missing, `post-install.sh` restores the archive before starting the server. An incomplete live database/key pair is not overwritten with an older copy.
- **Another volume or NAS:** the installer does not search other volumes. To move the configuration, stop the app and transfer a private copy of the complete state directory or recovery archive to the corresponding location on the new volume before installation.
- **Limits:** this is one recovery copy on the same disk, not protection against loss of the volume. It does not contain the files in your backup destinations, custom job databases outside `data/`, or external scripts and credentials. Protect these separately. The archive contains sensitive settings and their key; store off-volume copies privately.
- **Snapshots:** the hooks stop and resume the service; Snapshot Center determines which volumes/files are rolled back. Restoring a volume can also roll back its local recovery archive.
