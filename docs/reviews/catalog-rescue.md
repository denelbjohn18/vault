# Catalog copies and read-only recovery

The catalog contains the file keys. Keep an independently tested encrypted backup off the phone. Local redundancy cannot replace a missing original or help if the whole app is deleted.

## Local files

The existing slot bytes, original encryption and portable backup formats are unchanged. Each slot can have two extra protected, backup-excluded files in the same directory. The .mirror file is an independently written copy of the encrypted slot. The .receipt file holds the expected 32-byte slot digest. This detects accidental damage and mismatched generations. Access still requires authenticated decryption. A rollback of the entire store, including its receipt, is outside this protection.

Existing slots acquire copies on their next successful authenticated open. A failed copy refresh does not block access to a good primary. The user sees a backup warning. Previous app versions reject unknown filenames, so use a verified portable backup for a downgrade. Do not point an older build at the updated directory.

## Save ordering

1. Under the exclusive writer lock, write and verify the new primary, independent copy and receipt in temporary files. No mirror is used for pattern matching or normal unlock.
2. Check the active session again. Remove the old copy and receipt before replacing the primary. A crash here may leave only the old or new primary. A successful authenticated open recreates missing redundancy.
3. The primary rename publishes the change. Install the new copy and then the receipt. A failure after publication must never report that the import failed or restore a previous generation.
4. Reconcile pending originals only against a published, authenticated primary. Never use a recovery copy to run cleanup. An orphaned companion prevents fresh enrollment over a damaged store.

## Recovery drill

Use disposable files. Take a manual backup, lock, damage the synthetic primary and select Recover → Rescue files with its nine words. Check the selected originals through export review. Save a separate encrypted backup of active files where possible. Trash requires a separate explicit selection for export. The rescue view cannot edit originals, change access, purge or run an import. Lock revokes the view.

Repeat after changing the pattern, purging a file and interrupting a save. Check that an old copy with the current receipt is rejected, an uncommitted batch never appears and a lock cannot publish new data. A storage failure during publication can temporarily reduce redundancy. Test device power interruptions separately from ordinary process exits.

## Same-device recovery

Rescue files can open a healthy local catalog when a different vault is damaged. It skips unreadable candidates, rejects ambiguous matches and does not reset a pattern. Legacy inline files are available for reviewed export without migration. Regular enrollment and pattern changes still require all catalogs to be readable.

To retrieve files from an earlier backup, choose Restore a backup → Open read-only. Check the entire archive before showing any items. Attempt the same operation with an altered last chunk, a canceled task and incorrect words. None should open. Check that normal restore still refuses duplicate recovery words and that the local files are identical after rescue. The read-only session uses the protected temporary backup copy. Exported originals leave Vault unencrypted.

Choose **Save encrypted selection** for a new portable archive. Save the newly generated words separately and confirm them before exporting. Only selected active items, their linked resources and their favorites are copied. Folder paths are omitted. The app reads back the temporary archive before offering it to Files. Choose a new destination, test the saved file, then restore with its new words and an unused pattern to create a separate vault. No existing vault is merged or replaced.
