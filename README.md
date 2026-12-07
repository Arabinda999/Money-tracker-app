# Arabinda Money 💸

Personal finance app for Arabinda — **offline-first, private, fast**. Android (Flutter).

> Adding an expense must take under 5 seconds and 3 taps. Everything else is secondary.

## Status — v1.3.0 (Encrypted Sync & Backup) ✅

Ships an offline-first M3 app with 3-tap quick entry, transactions and undo, monthly and
envelope budgets, loans and credit-card statements/bills, reminders with Android
notifications (Mark paid / Snooze / Open), Reports with spending heat-map, PDF/CSV export,
Gold Tracker, **Wealth Hub** (Overview, Holdings, Net Worth, Goals), and **Encrypted Sync & Backup**.

**v1.3.0 Features** (Item 3):
- **Optional End-to-End Encrypted Sync**: Credential-free folder backend (Google Drive, OneDrive, Dropbox, Syncthing, local folder). Works fully offline by default.
- **AES-256-GCM + Argon2id**: Data encryption key wrapped by user passphrase (min 8 chars) or 24-word recovery phrase. Android Keystore cache for biometric unlock.
- **Recovery Phrase**: 24-word BIP39-style phrase (192 bits) for disaster recovery — never shown again after setup.
- **Daily/Weekly/Monthly Snapshots**: Encrypted SQLite VACUUM INTO snapshots with grandfather-father-son retention (7 daily, 4 weekly, 6 monthly; manual never auto-deleted).
- **Multi-Device Sync**: Device registration, revocation, conflict detection (LWW + manual), passphrase change with automatic re-wrap.
- **DPDP Act 2023 Compliant**: Opt-in consent, privacy policy, data export (JSON/CSV), double-confirm cloud data/account deletion.

**v1.2.0 Features**:
- **Wealth Hub**: Extended Assets hub with 4 tabs (Overview, Holdings, Net Worth, Goals), live auto-calculated net worth, asset management (FD, RD, Mutual Funds, Stocks, Real Estate, EPF, PPF, Gold, Cash, Bank), goal tracking with inflation adjustment, SIP/monthly gap calculations, and "How is this calculated?" info sheets.
- **Profile Page**: Rich money profile with salary-day month window, risk appetite, emergency fund targets, avatar photo picker with circular cropping, streaks, badges, and English/Hindi/Odia localization.
- **Tested Calc Library**: Integer-paise financial calculation engine (`lib/core/calc/`) covering FD, RD, PPF, SIP/lumpsum, EMI/PMT, NPER, RATE, CAGR, XIRR, IRR, GST, and Inflation with zero external math dependencies.

**v1.1.0 Features** (Item 1 + 2):
- **Transactions Filter Bar**: 3-row layout (Period | Account | Category | Type | Search), sticky search, 40dp pill chips, zero clipping at 360dp.
- **On-Device OCR Import**: ML Kit text recognition (camera/gallery) + PDF text extraction, pure-Dart parser for loan sanction letters and asset purchase receipts, schema v14.

Analyzer clean, **770+ tests green** (4 migration, 4 sync crypto, 4 sync engine, 4 sync snapshot, 4 recovery phrase).

Roadmap, schema, build guide, sync architecture, and the reminder test checklist live in [`docs/`](docs/).

## Quick start
```powershell
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run                     # on an emulator or USB-connected phone
```

## Tech
| Layer | Choice |
|---|---|
| UI | Flutter Material 3, Riverpod 3 state management |
| Data | Drift (SQLite), int-paise money, ISO dateKeys (IST-safe) |
| Architecture | feature-first clean architecture, repository pattern |
| Tests | `flutter test` — money math, month windows, summary logic, sync crypto |

## Project layout
```
lib/
  core/          formatting (money/dates), theme, shared widgets, constants
  data/          drift schema + repositories + prefs
  domain/        pure models & services (unit-testable)
  features/      onboarding, shell, home, quick_entry, transactions,
                 budgets, loans, reports, settings, import, sms_capture,
                 net_worth, bill_split, tax_saver, recurring_detection,
                 gst_scanner, home_widget, reminders, sync
```

## Sync Architecture
See [`docs/SYNC_AND_SECURITY.md`](docs/SYNC_AND_SECURITY.md) for:
- Encryption model (Argon2id → KEK → DEK → AES-256-GCM per blob)
- Data model (sync_records, sync_outbox, sync_kv, sync_conflicts, sync_devices, sync_snapshots)
- Sync protocol (push/pull, LWW merge, conflict resolution)
- Snapshot retention (7/4/6 + manual)
- Folder backend (credential-free)
- Multi-device management
- DPDP Act 2023 compliance

## Build & Release
```powershell
# Bump version in pubspec.yaml (e.g., 1.3.0+8)
flutter clean
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter build apk --split-per-abi --release
flutter build appbundle --release
```
Keystore: `android/app/upload-keystore.jks` (storePassword=android, keyAlias=upload)