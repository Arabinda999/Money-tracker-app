# Arabinda Money 💸

Personal finance app for Arabinda — **offline-first, private, fast**. Android (Flutter).

> Adding an expense must take under 5 seconds and 3 taps. Everything else is secondary.

## Status — Phase 9 ✅ + Phase 4 feature packs

Ships an offline-first M3 app with 3-tap quick entry, transactions and undo, monthly and
envelope budgets, loans and credit-card statements/bills, reminders with Android
notifications (Mark paid / Snooze / Open), and Reports: swipeable calendar months with a
spending heat-map, yearly chart, category/merchant/highlight breakdowns, full-text report
search and PDF/CSV export via the share sheet. Multi-account, demo-data mode, profile
salary-day month windows, privacy mode, Light/Dark/AMOLED theming with 6 accents.

**Phase 9** adds PIN + biometric app lock with auto-lock and screenshot blocking,
encrypted backup/restore (.ambackup), CSV import, English/Hindi/Odia (beta) localization,
final launcher icon and splash screen.

**Phase 4 feature packs** add UPI/bank SMS capture (review queue, background receiver,
sender allow-list), net-worth tracking, split bills, recurring-bill detection, a tax-saver
dashboard (80C/80D/24b), a home-screen widget, GST invoice scanning (ML Kit OCR + line
items), on-device PDF statement import with password support, and reusable **import
presets**: built-in bank layouts (HDFC/ICICI/SBI/Axis/Kotak/RBL/Federal) plus a CSV
column-mapping editor that saves custom presets.

Analyzer clean, **515 tests green**.

Roadmap, schema, build guide and the reminder test checklist live in [`docs/`](docs/).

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
| Tests | `flutter test` — money math, month windows, summary logic |

## Project layout
```
lib/
  core/          formatting (money/dates), theme, shared widgets, constants
  data/          drift schema + repositories + prefs
  domain/        pure models & services (unit-testable)
  features/      onboarding, shell, home, quick_entry, transactions,
                 budgets, loans, reports, settings, import, sms_capture,
                 net_worth, bill_split, tax_saver, recurring_detection,
                 gst_scanner, home_widget, reminders
```
