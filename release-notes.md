# Dhan Diary v2.4.0

Offline shared-expense ledger and settle-up. No new permissions, no accounts, no cloud, and no schema change on top of v2.3.2.

**Install:** use `DhanDiary-sideload-v2.4.0-arm64-v8a.apk` (most phones) or `DhanDiary-sideload-v2.4.0-universal.apk` if unsure. Both install over earlier sideload builds with the same signing key and keep your data. Play artifacts (`DhanDiary-play-v2.4.0.apk` / `.aab`) are attached for transparency. Verify against `SHA256SUMS.txt` before installing.

## What's new

### Shared-expense ledger and settle-up

- **Settings -> Tools -> Split bills** now shows outstanding amounts, paid counts, progress and an "All settled" badge. Tap any split for the live settle-up sheet.
- **Settle-up:** toggle each member's checkbox or tap **Settle all**; balances and the split's settled state update immediately and are kept in sync by create, edit and import.
- **Privacy mode** hides shared-expense amounts along with the rest of the app.

### Encrypted `.dhanShare` files

- **Export** a split with a passphrase of at least 8 characters. The file is saved through the system file picker wherever you choose.
- **Import** a received `.dhanShare` file from the list app bar or the empty state. Files are encrypted with PBKDF2-HMAC-SHA256 (120,000 iterations, random salt) and AES-256-GCM (random nonce), and contain no device or account identifiers.
- **Merges safely:** same date + title is merged without losing local settled state or local-only members; importing the same file twice changes nothing.
- Wrong passphrase, damaged or non-share files fail with a clear message and leave your data untouched. Everything stays offline - no accounts, no social graph, no network.

### Localization

- New strings in English, Hindi and Odia, with corrected Odia copy for the shared-expense screen.

### Compatibility

- Existing quick-add, edit, undo, backups and schema v18 are unchanged; no new Android permissions.
