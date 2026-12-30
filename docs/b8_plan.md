# Phase X: Offline Shared-Expense Ledger (B8)

## Goal
Implement a fully offline shared-expense ledger for households and friends, covering the Splitwise gap — encrypted local share files or folder sync, no accounts or social graph required.

## Scope (B8 from ROADMAP.md RICE 0.8)
- **Data model**: Bill split with multiple contributors, per-member payments, settlement tracking
- **Encrypted local share**: Serialize a split to a passphrase-encrypted `.ambackup`-style file (reuse existing encryption)
- **Import from shared file**: Receive a shared split file and merge into the local DB
- **Settle-up screen**: Show who paid what, net balances, "settle" button to clear a member's balance
- **UI**: New screen `lib/features/shared_expense/shared_expense_screen.dart` with sheet to add split, view splits, settle-up
- **Localization**: en/hi/or full parity for all new strings
- **Tests**: `test/shared_expense_shared_expense_test.dart` covering create, share, import, settle

## Out of scope
- No cloud backend, no accounts, no social graph
- No network permissions
- No real-time synchronization (folder sync is manual/explicit)

## Data model (extension of existing bill_split)
Extend existing `BillSplit` and `BillSplitMember` tables to add:
- `owedMinor` per member (net amount they're owed by the group)
- `settled` flag per member
Or alternatively, create a new `SharedExpense` entity that references `BillSplit` patterns.

## File format (encrypted sharing)
- JSON payload with `{ splitId, title, dateKey, totalMinor, members: [{userKey, nameMinor, owedMinor, settled}], checksum }`
- Wrapped in the existing AppDatabase encryption (SQLCipher-like via Dart `cryptography` or just `encrypt` package if already used)
- File extension: `.dhanShare`

## UI flow
1. From any screen (Transactions, Reports, Home), Fab → "Share expense" → New split sheet
2. Fill title, total amount, add contributors (name in selected language, optional share amounts)
3. Save → shows split in list; fab → "Settle-up" opens settle-up screen
4. Share split → file picker → save `.dhanShare` file locally (Downloads, etc.)
5. Receive shared file → file picker → passphrase prompt → merge into local splits

## Acceptance criteria (mirroring phone checklist format)
- [ ] New split can be created with 2–6 contributors, each with optional share amount
- [ ] Split appears in list on Shared Expense screen; total and per-member owed shown
- [ ] "Settle-up" screen shows net balance per member; "Settle" button zeros their `owedMinor`
- [ ] Shared `.dhanShare` file can be exported from one device and imported on another (same app version)
- [ ] Import merges splits without data loss; duplicate split titles are allowed (unique by dateKey+title)
- [ ] All new strings have en/hi/or translations; no missing-key fallbacks at 360dp/200%
- [ ] `flutter test` passes (1103/1103); `flutter analyze --no-fatal-infos` 0 errors
- [ ] Artifacts signed with same cert; `verify_apk.sh` OK

## Implementation phases
1. **Week 1**: Data model extension + repository methods (watchSettled, netBalance, createShared, importShared)
2. **Week 2**: UI screen + sheet + theming; EmojiIcon for member avatars; localization strings
3. **Week 3**: Encryption/decryption for share files; file-picker I/O; import merge logic
4. **Week 4**: Settle-up screen + button; end-to-end test; analyzer/test cleanup; size delta check

## Rationale
- Directly addresses the B8 item from the confirmed v2.3.0 roadmap
- Purely offline; reuses existing encryption/backup infrastructure
- Leverages existing bill_split code patterns (repository, providers, Drift)
- No new Android permissions needed
- Adds genuine sharing value without compromising the offline-first promise
