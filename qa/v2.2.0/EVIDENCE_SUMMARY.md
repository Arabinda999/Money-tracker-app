# v2.3.0 Step 1: Evidence Summary (Draft)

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

## 🐛 Bug Audit (root causes to be confirmed by subagent exploration)

| # | Bug | Status | Evidence |
|---|-----|--------|----------|
| 1 | Loan delete (trash/swipe/detail) — cascade & totals | To confirm | bug1.logcat |
| 2 | Loan saved without schedule — "All EMIs paid" 0/0, "Monthly EMI outflow" Rs 0 | To confirm | bug2.logcat |
| 3 | Scan-to-create loan — review screen, Create button | To confirm | bug3.logcat |
| 4 | Scan review — Create button above nav bar, theme | To confirm | bug4.logcat |
| 5 | Export/Import/Backup in release (R8 keeps, FileProvider, SAF, Drive) | To confirm | bug5.logcat |
| 6 | Safe-to-spend day count (today, IST, month-start) | To confirm | bug6.logcat |
| 7 | Transaction filter chips (40dp, "This month" clipping) | To confirm | bug7.logcat |
| 8 | Sideload side-by-side install | ✅ Fixed in v2.2.0 | bug8_after.png |

## 🙋 Hands-On (needs the user on the phone)

Permission prompts (SMS/camera/notification/mic), notification buttons, biometric enrollment, Google sign-in, WhatsApp share, backup password, custom date picker, receipt camera capture.

## 🔎 Notable for Step 3

Existing feature dirs that overlap planned Step 3 work: `recurring_detection`, `upi_mandates`, `voice_entry`, `sms_capture`, `gst_scanner`, `bill_split`, `home_widget`. Many Step 3 features may be partially present — RICE-scope "skip what exists".
