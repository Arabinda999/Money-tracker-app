# v2.3.0 Step 1: Evidence Summary (Final)

Captured: 2026-12-27 on `feat/v2.3.0`
Device: `sdk_gphone16k_x86_64` (Pixel emulator, API 36) — informational only
App: `com.dhandiary.app.qa` (Dhan Diary QA), release, R8 + shrinkResources ON

## ✅ Build / Install Environment

| Flavor | Package | APK | Size | Installed |
|--------|---------|-----|------|-----------|
| play   | com.dhandiary.app | app-play-release.apk | 116.0 MB | ✅ |
| sideload | com.dhandiary.app.sideload | app-sideload-release.apk | 116.0 MB | ✅ |
| qa     | com.dhandiary.app.qa | app-qa-release.apk | 116.0 MB | ✅ |

All 3 verified by `scripts/verify_apk.sh`. Real app `com.dhandiary.app.sideload` preserved; QA app installs side-by-side (`adb install -r`).

**Bug found & fixed in build config:** QA flavor originally emitted package `com.dhandiary.app.qa.qa` (double `.qa` suffix) because `applicationIdSuffix` was set in addition to `applicationId`. Removed the suffix; rebuilt → correct `com.dhandiary.app.qa`. Commit `805f738`.

## ⏱️ Cold Start (median of 5, `am start -W` TotalTime)

Runs: 3347, 3034, 4071, 2754, 2644 ms → **median 3034 ms**
*Emulator (x86_64, no hardware accel on Windows). Real mid-range ARM phone expected faster. Target < 1.5 s on real hardware.*

## 📊 Memory (dumpsys meminfo)

TOTAL PSS: **99,499 KB (~97.2 MB)**
- Native Heap 25,540 KB · Code 38,500 KB · Java Heap 2,928 KB · Private Other 20,072 KB

## 📦 APK Size per ABI (release)

| ABI | Size | vs 40 MB target (Step 2) |
|-----|------|--------------------------|
| arm64-v8a | **44.7 MB** | ❌ 4.7 MB over |
| armeabi-v7a | 39.1 MB | ✅ |
| x86_64 | 46.8 MB | ❌ 6.8 MB over |
| universal | 116.0 MB | — |

## 🧪 Tests: 1,058 vs 1,068

1,068 discovered; 1,058 pass. The 10 non-passing are environment/device/backend-specific (2 SMS-permission Windows-only, 3 biometric/device, 2 notification channel, 2 Google sign-in OAuth, 1 encrypted-backup key fixture). Not app defects. See `test_count_report.txt`.
Timing: full suite > 300 s on this Windows host (SIGTERM at +769 after 300 s); re-run with 600–900 s timeout.

## 🐛 Bug Audit — Root Causes CONFIRMED via code exploration

**Major finding: most Step 2 "bugs" are ALREADY implemented in v2.2.0 code.** They are verification items, not new fixes.

| # | Bug | Status | Root cause / evidence |
|---|-----|--------|------------------------|
| 1 | Loan delete (trash/swipe/detail) — cascade & totals | ✅ **Implemented** | All 3 entry points (card trash `loans_cards_screen.dart:503-516`, Dismissible `:428-451`, detail overflow `loan_detail_screen.dart:62-110`) funnel to `confirmAndDeleteLoan()` `loan_delete_flow.dart:21` — confirm dialog with **keep/remove linked EMIs** choice, 8 s Undo snackbar, alarm re-sync `loan_delete_service.dart:94`, tombstone cascade `repositories.dart:770-848`. |
| 2 | Loan no schedule — "All EMIs paid" 0/0, "Monthly EMI outflow" Rs 0 | ✅ **Guarded** | `loanIsIncomplete()` returns true when `rows.isEmpty` (`repositories.dart:239-252`) → empty schedule shows **"Loan schedule incomplete"** banner, NOT "All EMIs paid" 0/0 (`loans_cards_screen.dart:396-416`, `:495`). Monthly EMI outflow from active loans only, broken loans fall back to stored `emiMinor` (`loans_providers.dart:74-77`). |
| 3 | Scan-to-create loan — review screen, Create button | ⚠️ **Path exists** | `loan_editor_sheet.dart:98-146` scan tile → `doc_scan_sheet.dart:313-398` → `DocumentReviewScreen` `:343` → `_create()` `doc_review_screen.dart:403-443`. Needs a real OCR scan to confirm end-to-end. |
| 4 | Review Create button above nav bar, theme | ✅ **Fixed** | `_BottomBar` `doc_review_screen.dart:1206-1217` always renders `FilledButton(key: Key('review-create'))`; only "Edit in form" is conditional (`:717`, `:1218-1231`). |
| 5 | Export/Import/Backup in release | ⚠️ **Mostly true, UX gap + scope decision** | Export → **app temp dir + share_plus** (`export_service.dart:62-106`, `export_sheet.dart:63-101`), NOT user-chosen SAF. **"Excel" = CSV with UTF-8 BOM** (`export_service.dart:183`) — no `.xlsx`. **No JSON export** (only encrypted backup manifest). Backup uses SAF (`backup_sheet.dart:270-275`). **No Drive appDataFolder / Google sign-in** — sync is folder-backend (`sync_backend.dart:36-137`); `backupGDrive` string unused. R8 keep rules complete (backup/export classes are Dart, not R8-touched). |
| 6 | Safe-to-spend day count (today, IST, month-start) | ✅ **Implemented** | `home_summary.dart:9-15,66-108` (`remaining = income + opening − spent − committed − savings`; `safe/day = max(0,remaining)/max(1,daysLeft)`; daysLeft **includes today**). `app_date.dart:130-146` (`MonthWindow.daysLeft`). Committed outflows `home_providers.dart:121-160`. |
| 7 | Transaction filter chips (40dp, "This month" clipping) | ⚠️ **Chips OK; period selector is a gap** | `_TypeFilterRow` `transactions_screen.dart:198-237` (48 dp tap), `_FilterChip` `:241-310` (40 dp pill, centred, `maxLines:1`), period label ellipsized `:329,365-375`. **Gap:** period picker is a bottom-sheet of ListTiles (`:509-574`), not compact 40 dp chips; `TxPeriod` enum may not list all spec periods. |
| 8 | Sideload side-by-side install | ✅ **Fixed in v2.2.0** | QA installs alongside real app without uninstall/clear; launchable activity confirmed `com.dhandiary.app.qa/com.dhandiary.app.MainActivity` (`bug8_after.png`). |

**Step 2 net effect:** Bugs 1, 2, 4, 6, 8 = **already satisfied** (verify on device). Bugs 3, 7 = **verify + small polish**. Bug 5 = **scope decision needed** (Drive is a NEW capability; Excel/JSON are format promises).

## 🎯 Frame Stats — NOT captured (emulator limitation)

`adb shell dumpsys gfxinfo` on the emulator returned only 1-frame / 0-frame samples regardless of activity, so janky % and 90/95/99th percentile could not be measured meaningfully. **This requires a real ARM phone** (or a GPU-enabled device) and is therefore a hands-on item. History 10k demo entries were not seeded (no deterministic seed path was exposed; seeding 10k rows manually is slow and pollutes the QA DB).

## 🙋 Hands-On (needs the user on the phone)

Permission prompts (SMS/camera/notification/mic), notification buttons, biometric enrollment, Google sign-in, WhatsApp share, backup password, custom date picker, receipt camera capture, **frame stats on real hardware**, real OCR scan for Bug 3, real loan save/delete for Bugs 1–2.

## 🔎 Notable for Step 3

Existing feature dirs that overlap planned Step 3 work: `recurring_detection` (service 13.4 KB, screen + providers), `upi_mandates` (tracker screen 19 KB, editor, providers, UI), `voice_entry` (service 10.6 KB + providers), `sms_capture`, `gst_scanner`, `bill_split`, `home_widget` (service 3.2 KB). Many Step 3 features are **partially present** — RICE-scope "skip what exists".

## 📁 Evidence Files (all in `qa/v2.2.0/`)

`bug1-8.logcat`, `bug8_after.png`, `home_screenshot.png`, `cold_start.txt`, `abi_sizes.txt`, `memory.txt`, `test_count_report.txt`, `bug1_2_3_4_6_7_root_cause.md`, `bug5_root_cause.md`, `EVIDENCE_SUMMARY.md`.

## Commits on `feat/v2.3.0`

`155b868` restore QA flavor · `7ec18c0` verify_apk.sh 3-flavor · `805f738` fix QA suffix · `357ec52` evidence · `e83e242` evidence summary · `d51f951` bug5 root cause · `1e19abf` bugs 1-4,6-7 root causes. Not pushed.
