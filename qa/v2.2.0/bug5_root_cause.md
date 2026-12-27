# Bug 5 Root Cause: Export / Import / Backup in Release

Confirmed via code exploration (2026-12-27).

## Export (CSV / Excel / JSON / PDF)
- `lib/features/reports/export_service.dart` — `ReportExportService.export()` lines 62–106.
  Writes to **app temp dir** `/exports/`, NOT a user-chosen SAF location.
  - line 87–94: `getTemporaryDirectory()` + `Directory(.../exports)` + `file.writeAsBytes`.
- `lib/features/reports/export_sheet.dart` — `_export()` lines 63–101. **Shares** the temp file
  via share_plus (`SharePlus.instance.share(...)`), lines 73–80. Subtitle says
  "Saved to a temp file, then shared" (line 156).
- **Excel** = CSV with UTF-8 BOM (`buildTransactionsCsv()` line 183, `\uFEFF`) so Excel shows ₹.
  No `.xlsx` library. (export_sheet.dart lines 251–264 "Spreadsheet-ready CSV … UTF-8 BOM").
- **JSON export: does not exist as a user feature.** The only JSON is the encrypted backup
  manifest inside `BackupArchive` (`backup_archive.dart` lines 38–96).

## Import
- CSV: `lib/features/import/csv_import_sheet.dart` `_pickFile()` lines 42–102 — `FilePicker.pickFiles`
  custom ['csv']. `CsvImportService.decodeBytes()` `csv_import_service.dart` lines 699–718.
- PDF: `lib/features/import/pdf_import_sheet.dart` `_pickFile()` lines 52–86 — `FilePicker.pickFiles`
  custom ['pdf']. `pdf_import_service.dart` `prepare()` lines 39+ (`PdfTextExtractor` line 54).
- JSON import: none.

## Backup / Restore
- `lib/features/backup/backup_service.dart` — `createBackup()` lines 206–320 (PBKDF2-HMAC-SHA256 +
  AES-256-GCM, header map lines 274–288); `restoreBackup()` lines 322–420. Version 2 (line 24).
- `lib/features/backup/backup_sheet.dart` — create `_create()` lines 249–298 uses **SAF**
  `FilePicker.saveFile` (lines 270–275); restore `_pickAndRestore()` lines 50–120 uses `FilePicker.pickFiles`.

## Drive appDataFolder / Google sign-in — NOT PRESENT
- No `google_sign_in` dependency. No `appDataFolder` usage.
- Sync is a **folder backend**: `lib/features/sync/sync_backend.dart` `FolderSyncBackend` lines 36–137
  ("cloud folder the OS keeps in sync… No account or server is required").
- `backupGDrive` string exists (`app_strings.dart` 1102/2332/3545) but is UNUSED (no `text('backupGDrive')`).
- No `google-services.json` / google-services plugin / SHA-1 config.

## FileProvider / R8
- App declares **no FileProvider**. Export sharing uses the **share_plus** provider:
  `dev.fluttercommunity.plus.share.ShareFileProvider`, authority `${applicationId}.flutter.share_provider`
  (→ `com.dhandiary.app.flutter.share_provider`, or `.sideload`/`.qa` for flavors).
  Paths: `res/xml/flutter_share_file_paths.xml` (`<cache-path name="cache" path="share_plus/" />`).
- `android/app/proguard-rules.pro` (44 lines) keeps SQLCipher (16–23), ML Kit (25–29),
  Tink/flutter_secure_storage (31–33), flutter_local_notifications/Gson (35–39),
  Kotlin metadata + Flutter embedding (41–44).
- `build.gradle.kts` release: `isMinifyEnabled=true` (116), `isShrinkResources=true` (117),
  `proguardFiles(...)` (118). BouncyCastle PQC excluded (122–131).
- **Keep rules complete for the concern** — backup/export/import classes are Dart (AOT-compiled,
  R8 doesn't touch them). Native/Java reflection libs all covered.

## Tests
- `test/backup_service_test.dart` — logic round-trip only, not UI sheet.
- `test/report_export_test.dart` — CSV/PDF bytes, not the sheet or share call.
- `test/csv_import_service_test.dart`, `test/pdf_import_service_test.dart` — import logic.
- Gaps: no `backup_sheet.dart` UI test, no `export_sheet.dart` UI test, no SAF/Drive test.

## Implications for Step 2
1. "Export working in release" is **already largely true** (Dart, R8-safe). The gap is UX:
   exports land in a temp dir and are shared, not saved to a user-chosen folder.
   → Add a SAF save option (or keep share) and surface the resulting file path + result card.
2. **No real Excel** — if "Excel" is promised, either add an xlsx writer or be explicit it's CSV-BOM.
3. **No JSON export** — either add it or rename the format.
4. **No Drive appDataFolder / Google sign-in** — Step 2 asks for "Drive appDataFolder with the
   release SHA-1". This is a **new** capability, not a bug fix. Scope decision needed:
   implement a Drive backend (requires google_sign_in + Drive API + SHA-1) OR descope to
   folder-sync + document that Drive is a later feature.
5. **R8**: no keep-rule change required for backup/export (Dart). Verify in release build with a
   smoke test that a backup round-trips after minify (R8 could still affect plugin registrants).
