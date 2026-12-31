# B8: Offline Shared-Expense Ledger (as built in v2.4.0)

## Goal

A fully offline shared-expense ledger for households and friends: split bills,
track who has settled their share, and exchange encrypted `.dhanShare` files
with no accounts, social graph, cloud or network permissions.

## What shipped

- **Entry point:** Settings -> Tools -> **Split bills** (`BillSplitScreen`).
  The old unwired `lib/features/shared_expense/` placeholder was removed.
- **Ledger:** reuses `bill_splits` / `bill_split_members` (schema v18, already
  additive since v2.3.2). Each split row shows paid count, outstanding amount
  as privacy-masked `AmountText`, progress bar and an "All settled" badge.
- **Detail / settle-up sheet:** live split and members from Drift streams;
  per-member share, owes/settled state, tap-to-toggle settlement checkbox,
  **Settle all**, edit, and export.
- **Add/edit sheet:** title, date, total, note and member rows with equal-split
  helper and per-member shares (existing split UI).
- **Balance semantics** (`BillSplitRepository`):
  - unpaid member: `netOwedMinor = -shareMinor`, `isSettled = false`,
    `paidOn = null`;
  - settled member: `netOwedMinor = 0`, `isSettled = true`, `isPaid = true`,
    `paidOn` set to the first settlement date;
  - split: `owedMinor` = sum of unpaid shares (never negative),
    `isSettled` = has members and every member is settled.
  Create, update, `updateMemberPaid`, `setMemberSettled`, `settleMember`,
  `settleAll` and import all recompute the member and split fields in a single
  transaction. `watchSharedBalance` returns the outstanding receivable.
- **Encrypted share file** (`lib/features/bill_split/share_file_codec.dart`):
  - `.dhanShare` JSON envelope: `format`, `version`, `kdf`
    (`PBKDF2-HMAC-SHA256`), `iterations` (120,000), random 16-byte `salt`,
    `cipher` (`AES-256-GCM`), random 12-byte `nonce`, `cipherText`, `mac`;
  - passphrase minimum 8 characters; wrong passphrase, tampered ciphertext,
    malformed envelope, non-share file and newer-format files raise
    `ShareFileException` with user-facing messages;
  - payload: format/version, `exportedAt`, `splits: [{title, dateKey,
    totalMinor, note, members: [{name, shareMinor, isPaid, paidOn}]}]`.
  Device ids, account references, file paths and ids are never written.
- **Export:** detail sheet asks for passphrase + confirmation, encrypts and
  saves through `FilePicker.saveFile` to a user-chosen location.
- **Import:** list app bar / empty state uses `FilePicker.pickFiles`, checks
  the `.dhanShare` extension, asks for the passphrase and calls
  `BillSplitRepository.importSharedBytes`. Strict validation rejects bad dates,
  non-positive totals, duplicate member names, oversize fields, shares that
  exceed or do not add up to the total, and more than 500 splits / 50 members.
  Splits match by `dateKey` + normalised title (trimmed, case-insensitive):
  new splits are inserted, existing ones are merged - local-only members and
  local settled state are preserved, missing members are added, incoming
  settled state can settle a local member but never un-settle one. Re-import
  is idempotent.
- **Localization:** 13 new `sharedExpense*` keys in en/hi/or; existing `split*`
  keys retained; Odia shared-expense strings rewritten in Odia script.
- **Privacy:** amounts use `AmountText`; import/export only moves files through
  the user's picker; no new permissions and no network code.

## Acceptance criteria

- [x] Split can be created/edited with multiple contributors and per-member
  shares.
- [x] Shared-expense list shows total, paid count, outstanding and settled
  state; detail sheet shows per-member share and owes/settled state.
- [x] Settling a member zeroes their balance, stamps `paidOn`, and updates the
  split's outstanding total and settled flag; **Settle all** settles everyone.
- [x] `.dhanShare` exported on one device imports on another and round-trips
  all split/member data.
- [x] Import merges by date + title, preserves local state, allows the same
  title on different dates and is idempotent.
- [x] Wrong passphrase/tampered/malformed files fail cleanly without touching
  the database.
- [x] en/hi/or key parity and placeholder checks pass; all new UI copy is
  localized.
- [x] `flutter test` and `flutter analyze --no-fatal-infos` are green (no
  errors/warnings).

## Tests

`test/shared_expense_test.dart` (17 tests): codec round-trip and fresh
salt/nonce, short passphrase, wrong passphrase, tamper, malformed envelope,
create balances, settle/unsettle, settle-all, update preserves ids and
recomputes, `updateMemberPaid`, `settleMember`, export/import round-trip,
idempotent re-import, merge preserving local state, same title on another
date, wrong passphrase/damaged payload leaves DB untouched, missing split
export error, and the widget settle-up flow.

## Follow-up (not in this release)

- Real-phone ARM install matrix over v2.3.2 remains pending until a physical
  Android device is connected; emulator x86_64 and CI matrices cover install,
  update, fresh install and Play/Sideload coexistence.
- Folder-sync pairing and receipts remain separate roadmap items.
