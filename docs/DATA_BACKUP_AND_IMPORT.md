# Backup, restore and import

Everything in this document happens **on the phone**. Dhan Diary does not
upload the database, receipts, statements or backups anywhere, and there is no
Google Drive, OAuth or cloud account in the current build.

## Backup and restore

Profile → Data → **Backup now**, or Profile → Preferences → **Backup & restore**.

- **Create backup** writes a passphrase-locked `.ambackup` file through the
  system file picker. Keep it wherever you keep important files.
- **Restore backup** reads a `.ambackup` (or `.dhbackup`) file, shows the
  backup date and row counts, then — only after the passphrase is verified and
  the snapshot passes `PRAGMA integrity_check` — replaces the data on this
  phone.
- The app lock/PIN stays as it is. A restore does not change device settings.

### What the file contains

| Format | Contents |
| --- | --- |
| v2 (current) | SQLite database, encrypted receipt/document blobs, the attachment key, profile avatar, SHA-256 checksum |
| v1 (legacy) | Raw SQLite database only, still restorable |

Both formats use AES-256-GCM with a PBKDF2-HMAC-SHA256 key (120,000
iterations). The JSON header is authenticated with an HMAC before any bytes are
trusted, so a wrong passphrase or a tampered file is rejected without touching
live data.

### Safety copies

- Before a restore, the current database is snapshotted to
  `safety/pre-restore-*.sqlite` in app support storage (last 5 kept).
- Before an import, the current database is snapshotted to
  `safety/pre-import-*.sqlite` (last 3 kept).
- Profile → Data → **Delete all data** removes the database, attachments,
  attachment key, avatar, device settings, app-lock/sync secrets **and these
  safety snapshots**. Backups you saved outside the app are yours and are not
  touched.

Cross-package restores (Play build ↔ sideload build) rewrite attachment paths to
the current app-support directory, so receipts keep opening.

## Import

Profile → Data → **Import data**.

### CSV

- Reads UTF-8 (with or without BOM), UTF-16 LE/BE with a BOM, and falls back to
  Latin-1 for older bank exports.
- Auto-detects comma, tab, semicolon and pipe delimiters.
- Auto-detects Date, Account, Amount, Note/Narration, Category, Type, DR/CR,
  and **separate Debit/Credit amount columns**.
- Built-in presets (HDFC, ICICI, SBI, Axis, Kotak, app export) and a custom
  column mapper remain available; choosing **Auto-detect columns** is the
  default.
- The preview shows rows ready, duplicates skipped, rows rejected and any new
  categories before anything is written.
- A bare positive amount with no Type, DR/CR or debit/credit column is reported
  as ambiguous instead of being guessed as income.

### Bank statement PDF

- Reads the PDF text layer on-device; password-protected statements are
  supported. Image-only/scanned PDFs still need a CSV export from the bank.
- The PDF plan goes through the same preview, duplicate detection, snapshot and
  undo path as CSV.

### Undo

After an import, the confirmation snackbar and the result card offer **Undo**.
Undo deletes exactly the transaction ids created by that run and removes
categories that the run created and nothing else now uses.

## Release (minified / R8) backup smoke

The backup format, KDF/AES-GCM and SQLite snapshot are Dart/JNI code and are
not touched by R8. R8 can only break the native glue around the flow:
`flutter_secure_storage` (Tink) for the attachment key, `file_picker` (SAF)
for the save/open dialogs, and `share_plus`. Run this once on every release APK
after `flutter build apk --release ...` on a real device:

1. Add an account, two transactions and attach a receipt photo.
2. Profile → Data → **Backup now**, save the `.ambackup` to a folder (SAF).
3. Confirm the file exists and is non-empty; note the row counts in the sheet.
4. Uninstall (or **Delete all data**), reinstall the release APK.
5. **Restore backup** → wrong passphrase → unchanged/empty, error shown.
6. Restore with the right passphrase → counts match, the receipt opens
   (proves Tink key import survived R8) and a new transaction can be saved.
7. Create a second backup after the restore → it restores again.

The host-side half of this smoke is `test/backup_release_roundtrip_test.dart`
(production defaults: 120,000 PBKDF2 iterations, `Isolate.run`, real file I/O,
fresh database + fresh attachment key). It runs in the normal `flutter test`
suite; the steps above cover the JNI/Tink/SAF layer the host cannot.

## Phone checklist (release APK)

1. Install the release APK with the existing signing key and confirm the app
   opens without a crash.
2. Add an account and two transactions; attach one receipt.
3. Create a backup to a folder you can browse; confirm the file appears.
4. Restore that backup with a wrong passphrase → data is unchanged and an error
   is shown.
5. Restore with the correct passphrase → counts match, receipt still opens, and
   `safety/pre-restore-*.sqlite` exists (debug/inspect via app-private storage).
6. Import a bank CSV with separate Debit/Credit columns → preview shows the
   right debit/credit split; import, then Undo → rows disappear.
7. Import a semicolon or UTF-16 CSV → it opens without a manual conversion.
8. Import a password-protected PDF → preview appears, then import and Undo.
9. Profile → Data → Delete all data → onboarding appears, receipt no longer
   opens, and no avatar/attachment/safety files remain.
10. Re-run analyze/tests on the branch and archive the APK and test notes.

### Emulator run (2026-12-16)

Signed release `app-sideload-release.apk` on an Android 15 x86_64 emulator
(no Play services needed): Profile → Data export produced a PDF and opened the
share sheet; CSV import reached the file picker, previewed 2 rows, imported
and Undo removed them; Create backup saved
`arabinda-money-2026-12-16.ambackup` (213 KB) through the system save picker;
restore preview showed the date/counts and completed with the passphrase; Delete
all data returned the app to onboarding.

That run also caught a release-only bug: `createBackup`'s isolate closure read
the `iterations` field, capturing the service and its drift database, so backup
creation always failed with an unsendable-isolate error in the release APK.
The value is now copied to a local, and a default-background regression test
was added (`backup_service_test.dart`). Steps 2, 5 (attachment/avatar and
`safety/` inspection) and 8 (password-protected PDF) still need a manual pass
with real receipts/statements and a debuggable or rooted build.

## Known gaps

- No Excel (`.xlsx`), JSON import/export or OCR of scanned PDFs yet.
- Automatic/scheduled cloud backup is intentionally absent.
- The live SQLite database itself is not encrypted at rest; backups,
  attachments and secure-storage keys are.
