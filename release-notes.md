# Dhan Diary v2.3.2

Scan-to-create for loans, plus CI/release fixes. No new permissions, no cloud dependency, and the existing quick-add, edit and undo flows are unchanged.

**Install:** use `DhanDiary-sideload-v2.3.2-arm64-v8a.apk` (most phones) or `DhanDiary-sideload-v2.3.2-universal.apk` if unsure. Both install over earlier sideload builds with the same signing key and keep your data. Play artifacts (`DhanDiary-play-v2.3.2.apk` / `.aab`) are attached for transparency. Verify against `SHA256SUMS.txt` before installing.

## What's new

### Scan-to-create loan

- **Loans & Cards → + → Scan loan document** reads a sanction letter or statement on-device (camera, gallery or PDF), lets you review every extracted field, then creates the loan in one step.
- **One transaction:** the loan, its full amortization schedule and the optional encrypted document copy are written together; duplicate scans of the same lender, amount and tenure are rejected with a clear message.
- **First EMI date honoured:** when the document prints a first EMI date, the schedule starts on that date (with day clamping for short months).
- **Undo:** the confirmation snackbar can remove the new loan, schedule and attachment again for 8 seconds.
- **Edit in form:** choose "Edit in form" on the review screen to open the Add loan form prefilled from the scan and save manually.

### CI and release pipeline

- **Restored green main:** reverted the non-compiling intermediate commits that broke `flutter analyze` and removed the unused imports flagged by CI.
- **Release workflow:** passes the previous release tag to the emulator install-matrix job and unpacks build artifacts at the workspace root where the install-matrix script expects them.
- **Version:** bumped to 2.3.2 (build 18) for a clean release tag.

### Compatibility

- Existing Phase 1 quick-add flow, edit flow, schema and backups are unchanged; no new Android permissions.
