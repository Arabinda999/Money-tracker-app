# Arabinda Money 💸

Personal finance app for Arabinda — **offline-first, private, fast**. Android (Flutter).

> Adding an expense must take under 5 seconds and 3 taps. Everything else is secondary.

## Status — v1.2.0 (Wealth Hub + Profile) ✅

Ships an offline-first M3 app with 3-tap quick entry, transactions and undo, monthly and
envelope budgets, loans and credit-card statements/bills, reminders with Android
notifications (Mark paid / Snooze / Open), Reports with spending heat-map, PDF/CSV export,
Gold Tracker, and **Wealth Hub** (Overview, Holdings, Net Worth, Goals).

**v1.2.0 Features**:
- **Wealth Hub**: Extended Assets hub with 4 tabs (Overview, Holdings, Net Worth, Goals), live auto-calculated net worth, asset management (FD, RD, Mutual Funds, Stocks, Real Estate, EPF, PPF, Gold, Cash, Bank), goal tracking with inflation adjustment, SIP/monthly gap calculations, and "How is this calculated?" info sheets.
- **Profile Page**: Rich money profile with salary-day month window, risk appetite, emergency fund targets, avatar photo picker with circular cropping, streaks, badges, and English/Hindi/Odia localization.
- **Tested Calc Library**: Integer-paise financial calculation engine (`lib/core/calc/`) covering FD, RD, PPF, SIP/lumpsum, EMI/PMT, NPER, RATE, CAGR, XIRR, IRR, GST, and Inflation with zero external math dependencies.

Analyzer clean, **746 tests green**.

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
