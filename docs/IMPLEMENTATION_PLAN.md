# Implementation Plan: Remaining High-Value Features

**Generated:** 2026-11-30  
**Current State:** Voice Entry v2 shipped, 482 tests passing, `dart analyze` clean

---

## 📋 Master Plan Overview

| Phase | Sprint | Feature | Effort | Dependencies |
|-------|--------|---------|--------|--------------|
| **1** | 1A | **Gold Tracker** | Medium | None |
| **1** | 1B | **SIP / Mutual Fund Tracker** | Medium-High | Gold Tracker (shared asset infra) |
| **2** | 2A | **Cloud Backup (Google Drive)** | High | Encryption, Auth |
| **2** | 2B | **Cloud Backup (WebDAV / Generic)** | Medium | 2A infra |
| **3** | 3A | **Family Mode - Core Sync** | High | Cloud Backup infra |
| **3** | 3B | **Family Mode - Shared Budgets & Settle** | Medium | 3A |
| **4** | 4A | **Net Worth & Goals v2** | Medium | Gold/SIP trackers |
| **4** | 4B | **FIRE / Retirement Calculator** | Medium | 4A |
| **5** | 5A | **UPI SMS Auto-Entry + Review Queue** | Medium | SMS Capture infra |
| **5** | 5B | **Bank CSV Kind Inference** | Low-Medium | Import infra |
| **6** | 6A | **Subscription Manager** | Low | Recurring Detection |
| **6** | 6B | **Export Enhancements (Tally, Scheduled)** | Low-Medium | Reports infra |
| **7** | 7A | **Wear OS Companion** | Medium | Voice Entry, Widgets |
| **7** | 7B | **iOS App Intents / Siri Shortcuts** | Medium | Voice Entry |

---

## 🏗️ Phase 1: Asset Trackers (Gold + SIP)

### Sprint 1A: Gold Tracker

#### Data Model
```dart
// New table: gold_holdings
// id, purchase_date, grams, purity (22K/24K/18K), 
// purchase_price_per_gram, making_charges, 
// vendor, notes, account_id (source account)
// Current valuation: grams * current_rate(purity)
```

#### Files to Create
| File | Purpose |
|------|---------|
| `lib/domain/models/gold_holding.dart` | Data class + math (XIRR not needed, simple CAGR) |
| `lib/data/db/tables/gold_holdings.dart` | Drift table |
| `lib/data/repositories/gold_repository.dart` | CRUD + stream |
| `lib/features/gold/gold_providers.dart` | Riverpod providers |
| `lib/features/gold/gold_screen.dart` | Main screen (holdings list + summary) |
| `lib/features/gold/gold_editor_sheet.dart` | Add/edit holding |
| `lib/features/gold/gold_rate_service.dart` | Rate fetch (MCX/IBJA/API) + cache |
| `lib/features/gold/gold_chart.dart` | Value over time chart |

#### UI/UX
- **Tab in Loans & Cards screen** or new bottom nav (decide after)
- Holdings list: grams, purity, buy price, current value, P&L %
- Summary card: Total grams, Invested, Current Value, Absolute P&L
- Rate source selector (MCX, IBJA, manual)
- Auto-refresh rate daily (WorkManager)

#### Tests
- Repository CRUD
- Valuation math (purity conversion, making charges)
- Rate service caching

---

### Sprint 1B: SIP / Mutual Fund Tracker

#### Data Model
```dart
// New tables: mf_folios, mf_transactions, mf_schemes (cached)
// Folio: folio_number, amc, pan, holder_name, status
// Transaction: folio_id, date, type (buy/sell/sip/swp/stp/dividend), 
//   units, nav, amount, scheme_code
// Scheme: code, name, amc, category, plan (direct/regular), 
//   nav_date, nav_value (cached)
```

#### Files to Create
| File | Purpose |
|------|---------|
| `lib/domain/models/mf_models.dart` | Folio, Transaction, Scheme, XIRR math |
| `lib/data/db/tables/mf_*.dart` | Drift tables (3) |
| `lib/data/repositories/mf_repository.dart` | CRUD + XIRR calc |
| `lib/features/mf/mf_providers.dart` | Riverpod providers |
| `lib/features/mf/mf_screen.dart` | Main screen (folio list → scheme detail) |
| `lib/features/mf/mf_editor_sheets.dart` | Add folio, add transaction, import CAS |
| `lib/features/mf/mf_nav_service.dart` | NAV fetch (AMFI / mfapi.in) + cache |
| `lib/features/mf/mf_xirr.dart` | XIRR calculation (per scheme, per folio, overall) |
| `lib/features/mf/mf_cas_parser.dart` | Parse CAMS/Karvy CAS PDF/CSV |
| `lib/features/mf/mf_charts.dart` | Portfolio allocation, XIRR trend, SIP calendar |

#### UI/UX
- **Tab in Loans & Cards** or new section
- Folio list: AMC, total invested, current value, XIRR
- Scheme detail: transactions, SIP schedule, XIRR
- "Import CAS" button (PDF/CSV) → auto-create transactions
- SIP calendar: upcoming dates, amounts
- Portfolio allocation pie (equity/debt/hybrid/other)

#### Tests
- XIRR accuracy (known cashflows)
- CAS parser (sample files)
- NAV service caching

---

## ☁️ Phase 2: Cloud Backup & Sync

### Sprint 2A: Google Drive Backup

#### Architecture
```
Local DB → Export JSON (encrypted) → Google Drive App Folder
                ↓
         AES-256-GCM (key from user passphrase + PBKDF2)
                ↓
         Restore: Download → Decrypt → Import → Replace DB
```

#### Files to Create/Modify
| File | Purpose |
|------|---------|
| `lib/features/backup/backup_encrypt.dart` | Encryption/decryption (AES-GCM + PBKDF2) |
| `lib/features/backup/gdrive_service.dart` | Google Drive API (App Folder scope) |
| `lib/features/backup/backup_providers.dart` | Providers for backup state |
| `lib/features/backup/backup_screen.dart` | UI: backup now, restore, settings |
| `lib/features/backup/backup_scheduler.dart` | WorkManager periodic backup |
| `android/app/src/main/AndroidManifest.xml` | Drive scope permission |
| `ios/Runner/Info.plist` | Drive scope (if iOS) |

#### UI/UX
- Settings → Backup & Sync
- "Connect Google Drive" (OAuth)
- Passphrase setup (required for encryption)
- Manual "Backup Now" / "Restore"
- Auto-backup toggle (daily/weekly)
- Last backup timestamp, size
- Multiple backup versions (keep last 5)

#### Security
- Passphrase never stored (derived on-demand)
- Salt stored with backup metadata
- Integrity check (HMAC) on restore
- No plaintext ever leaves device

---

### Sprint 2B: WebDAV / Generic Backup

- Same encryption, different transport
- Configurable URL, username, password
- Test with Nextcloud, ownCloud, Synology

---

## 👨‍👩‍👧‍👦 Phase 3: Family / Shared Mode

### Sprint 3A: Core Sync Engine

#### Approach
- **Peer-to-peer** via WebRTC (local LAN) + **Relay** via encrypted WebSocket
- **CRDT** for conflict-free merging (Yjs or custom last-write-wins with vector clocks)
- **Invite flow:** Generate QR code / link → recipient scans → pair devices
- **Permission levels:** Viewer, Editor, Admin

#### Files
| File | Purpose |
|------|---------|
| `lib/features/family/family_models.dart` | Group, Member, Permission, SyncState |
| `lib/features/family/sync_engine.dart` | CRDT/WebRTC/WebSocket logic |
| `lib/features/family/family_providers.dart` | Providers |
| `lib/features/family/family_screen.dart` | Group management, invites |
| `lib/features/family/pairing_sheet.dart` | QR code scanner/generator |

#### Schema Changes
- Add `group_id`, `synced_at`, `version_vector` to transactions, budgets, categories
- New tables: `family_groups`, `family_members`, `sync_log`

---

### Sprint 3B: Shared Budgets & Settle-Up

- Shared budget: group-wide limit, per-member visibility
- Settle-up: who owes whom, minimal transactions
- Integration with Bill Split

---

## 📊 Phase 4: Net Worth & Goals v2

### Sprint 4A: Enhanced Net Worth

- Asset classes: Equity, Debt, Gold, Real Estate, Cash, Crypto, Other
- Per-asset allocation % with drift alerts
- Historical net worth chart (monthly snapshots)
- Liability tracking (loans, credit cards) integrated

### Sprint 4B: FIRE / Goal Calculator

- **Retirement Corpus:** Current age, target age, monthly expenses, inflation, return assumptions
- **SIP Required:** Reverse calculate monthly SIP needed
- **Goal Planner:** Multiple goals (house, education, travel) with priority
- **Monte Carlo:** Optional simulation for probability of success

---

## 📱 Phase 5: SMS & Import Enhancements

### Sprint 5A: UPI SMS Auto-Entry + Review Queue

- Background `RECEIVE_SMS` receiver (already exists)
- Parse → Create draft → Add to "Review Queue" screen
- Per-sender rules: Auto-approve trusted, quarantine unknown
- Batch approve/reject
- Learn from corrections

### Sprint 5B: Bank CSV Kind Inference

- Detect Dr/Cr columns → auto-map to Expense/Income
- Heuristics: column names, sign, narration patterns
- Confidence score → auto-apply high confidence

---

## 🔧 Phase 6: Quality of Life

### Sprint 6A: Subscription Manager

- Dedicated screen from Recurring Detection
- Group by merchant, show next charge, annual total
- "Cancel reminder" action links
- Export subscription list

### Sprint 6B: Export Enhancements

- Tally XML format (voucher export)
- Custom column CSV
- Scheduled email reports (via backup infra)
- PDF statement with branding

---

## ⌚ Phase 7: Platform Extensions

### Sprint 7A: Wear OS

- Complication: Current balance, today's spend
- Voice entry trigger → phone app
- Quick expense logging (preset categories)

### Sprint 7B: iOS App Intents

- "Hey Siri, log 500 rupees for food"
- Shortcuts integration
- Lock screen widget

---

## 🛠️ Technical Standards (All Phases)

| Standard | Requirement |
|----------|-------------|
| **Tests** | Unit + Widget + Integration ≥ 90% coverage for new code |
| **Static Analysis** | `dart analyze` = 0 errors, 0 new warnings |
| **Architecture** | Riverpod Notifier + Repository + Drift |
| **Privacy** | No network without explicit user action; E2E encryption for cloud |
| **Offline-First** | All features work without internet |
| **India-First** | Rupee formatting, Hindi/Odia i18n, Indian APIs (MCX, AMFI) |
| **Accessibility** | Semantics labels, contrast, font scaling |
| **Performance** | Lazy loading, pagination, background isolates for heavy parse |

---

## 🚀 Execution Order (Immediate Next Steps)

1. **Gold Tracker** — Start now (no dependencies)
2. **SIP Tracker** — After Gold (shared asset infra)
3. **Cloud Backup** — After both trackers (backup includes new tables)
4. **Family Mode** — After Cloud Backup (uses same transport)
5. **Net Worth v2** — After Gold/SIP (data source)
6. **SMS Auto-Entry** — Parallel (builds on existing SMS)
7. **Rest** — Prioritize by user feedback

---

## 📝 Notes

- Each sprint = ~2 weeks (part-time) or ~1 week (full-time)
- Merge to `main` after each sprint with passing CI
- Tag releases: `v2.1.0-gold`, `v2.2.0-sip`, `v2.3.0-cloud`, etc.
- Update `CHANGELOG.md` and `PHASE4_FEATURES.md` per release