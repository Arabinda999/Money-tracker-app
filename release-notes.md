## Dhan Diary 1.5.1 — reliable local data, backup and import

This release makes Profile → Data and local backup/import trustworthy. There is
no Google Drive, OAuth or cloud account; everything happens on your phone.

### What changed

- **Profile → Data works end to end**
  - Export opens the real CSV/PDF statement sheet.
  - Import opens CSV and bank-statement PDF import.
  - Backup now opens the local encrypted `.ambackup` sheet.
  - Delete all data wipes the database, encrypted attachments and key, avatar,
    device settings, app-lock/sync secrets and internal safety snapshots.
- **Checksummed v2 encrypted backup**
  - `.ambackup` carries the SQLite database, encrypted receipts/documents, the
    attachment key and the profile avatar.
  - SHA-256 checksum, authenticated header, AES-256-GCM payload, PBKDF2-HMAC-SHA256
    key derivation.
  - Attachment paths are rewritten on restore, so Play ↔ sideload restores keep
    receipts working.
  - Legacy v1 (database-only) backups still restore.
  - A pruned pre-restore safety snapshot is written before live data is replaced.
- **Release-path backup fix**
  - `createBackup` captured the service and its drift database inside the
    background isolate closure, so Create backup failed in the release APK with
    an unsendable-isolate error. The closure no longer captures the database and
    a regression test covers the default background path.
- **Safer, undoable import**
  - Reads UTF-8/BOM, UTF-16 and Latin-1; detects comma, tab, semicolon and pipe
    delimiters.
  - Auto-detects Date, Account, Amount, Narration, Category, Type, DR/CR and
    separate Debit/Credit columns.
  - An unsigned positive amount with no type/debit-credit hint is reported as
    ambiguous instead of guessed as income.
  - CSV and PDF imports take a pre-import safety snapshot and offer Undo; new
    categories are cleaned up on undo.

### Verification

- **Emulator (Android 15, signed release sideload APK):** PDF export/share, CSV
  preview → import → undo, encrypted backup saved through the system picker,
  restore preview and restore with passphrase, Delete all data → onboarding.
- **Tests:** 865 passing (`flutter test`), including new tests for v2 backup
  round-trip, v1 restore, attachment/avatar restore, isolate background path,
  CSV delimiters/encodings/debit-credit inference, undo, and delete-all
  including safety snapshots.
- **Analyze:** 0 errors, 0 warnings; 19 info-level lints.

### Build identity

- `com.dhandiary.app` (Play) / `com.dhandiary.app.sideload`, versionCode **12**,
  versionName **1.5.1**
- Signed with the same upload key as 1.5.0 — certificate SHA-256
  `676234B01D676FFC75C7416AEC8391E70DCA1C1193E7A7F5763DA001E21F02F9`
- Play flavor declares **no SMS permissions**; sideload flavor keeps optional
  SMS capture.

### Artifacts

| File | Size | SHA-256 |
|------|------|---------|
| `DhanDiary-Play-Release.aab` | 101.3 MB | `F5A59C9B0955A86F23402FCA2853A42BE2B111FFBC7C71CAE8DE9B41D700E686` |
| `DhanDiary-Play-Release.apk` | 124.1 MB | `CCBD6861948DB03C499058CDC99553CA7DBB42F512F3B5EF43A33649DDD4CD54` |
| `DhanDiary-Sideload-Release.apk` | 124.1 MB | `795FF3DE6A4AF81C33B51E4215A2CBA984FDB68D6EAC1116F20CA4AC7284F93E` |

### Known limits

- No Excel (`.xlsx`), JSON import/export or OCR of scanned-image-only PDFs yet.
- Automatic/scheduled cloud backup is intentionally absent.
- The live SQLite database itself is not encrypted at rest; backups,
  attachments and secure-storage keys are.
