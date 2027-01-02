# Migrate to Duplicati for ADM

To move from the [previous ASUSTOR application](https://www.asustor.com/fr/app_central/app_detail?id=1446&type=) to `duplicati-backup`, export **one configuration file per backup job**. This transfers the job settings; the backed-up files stay at their destination, and the local job database is not part of the export.

## 1. Export jobs from the old application

1. Wait for any running operation to finish. Open a backup job and select **Export -> To file**.
2. Enable export encryption and choose a password. If offered, include stored passwords and passphrases in the encrypted file. The **export password** unlocks this file only. Keep the original backup encryption passphrase and destination credentials.
3. Save the file to your computer and the export password to your password manager. Repeat for each job.
4. Once all exports are saved, **stop the old application in App Central**. Keep it installed until you finish verification. The two applications must not write to the same backup destination at the same time.

## 2. Import jobs into the new application

1. Install the new application. For your first sign-in, use the password in `Home/@Duplicati.txt` in your ADM administrator’s personal folder.
2. Select **Add backup -> Import from a file**, choose an exported file and enter its export password.
3. Before saving the job, disable its schedule. Check the source paths, filters and retention policy. Make sure the destination points to the **exact folder containing the existing backups**, then test the connection. Re-enter any missing credentials and use the original backup encryption passphrase.
4. If prompted, select **Database -> Recreate** for the job to rebuild its local database from the existing destination. Repeat the import for each remaining job.

## 3. Verify the migration before uninstalling

1. For each job, select **Restore** and choose a backup version from **before the migration**. Restore one file to a test folder and check its contents.
2. If earlier versions are missing, leave the schedule disabled and check the destination folder and backup encryption passphrase. After a successful restore, run a manual backup. Re-enable the schedule once that backup succeeds.
3. Uninstall the old application only after you have verified every job.
