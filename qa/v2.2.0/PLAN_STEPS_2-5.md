# v2.3.0 Steps 2–5 — Execution Plan (Draft for approval)

Prepared: 2026-12-27 on `feat/v2.3.0` after Step 1 evidence (see `qa/v2.2.0/EVIDENCE_SUMMARY.md`).
**This plan is NOT started. It is presented for review; work begins only on "go".**
Each step ships on a small branch/PR off `feat/v2.3.0`. No direct pushes to `main`.

---

## Step 2 — Fixes & Performance (verification-heavy)

### 2.1 Bug audit outcome (from Step 1 root-cause confirmation)

Most of the 8 audited "bugs" are **already implemented** in v2.2.0 code. They are verification items, not new fixes:

| # | Bug | Action |
|---|-----|--------|
| 1 | Loan delete (trash/swipe/detail, cascade, undo, alarms) | ✅ Implemented — verify on device (hands-on) |
| 2 | Loan no schedule → 0/0 "All EMIs paid", Rs 0 outflow | ✅ Guarded — verify on device with a real loan |
| 3 | Scan-to-create loan end-to-end | ⚠️ Path exists — verify with a real OCR scan (hands-on) |
| 4 | Review screen Create button visibility/theme | ✅ Fixed — verify |
| 5 | Export/Import/Backup in release | ⚠️ **Scope decision** (see 2.2) |
| 6 | Safe-to-spend day count (today/IST/month-start) | ✅ Implemented — verify month-start config |
| 7 | Filter chips 40dp / "This month" | ⚠️ Chips OK — **period-selector scope** (see 2.3) |
| 8 | Sideload side-by-side install | ✅ Fixed in v2.2.0 |

**Net:** Steps 2 is mostly *verification + small polish*, not a big fix batch.

### 2.2 Bug 5 scope decision (export/import/backup)

Confirmed by exploration (`bug5_root_cause.md`):
- **Export** writes to app temp dir + share_plus — **no user-chosen location**.
- **"Excel"** = CSV with UTF-8 BOM (no `.xlsx` writer exists).
- **No JSON export** (only the encrypted backup manifest is JSON).
- **No Drive `appDataFolder` / Google sign-in.** Sync is a folder-backend; `backupGDrive` string is unused.
- R8 keep rules are complete (backup/export classes are Dart, not R8-touched).

**Decision needed (3 options, recommend B):**
- **A. Implement Drive** — add `google_sign_in` + Drive API + SHA-1 + `appDataFolder`. Largest effort; new permission/network surface; conflicts with offline-first rule.
- **B. (Recommended) Improve local export UX + document scope** — add a SAF save option alongside share, surface the result path, be explicit that "Excel" = CSV-BOM, drop or rename any "JSON" promise, and keep folder-sync as the sync story. Drive deferred to a later release.
- **C. Descope entirely** — leave export as-is; only fix R8/backup round-trip smoke test.

### 2.3 Bug 7 period-selector scope

Chips meet the 40dp spec; the gap is the **period selector** (currently a bottom-sheet of ListTiles) and whether `TxPeriod` covers the full requested set (Today / This week / This month / Last month / This year / Custom). **Decision:** either (a) restyle as compact chips + add missing periods, or (b) keep the sheet but add the missing periods and verify labels.

### 2.4 Performance baselines → targets

| Metric | Baseline (Step 1) | Target | Where measured |
|--------|-------------------|--------|----------------|
| Cold start | 3034 ms median (emulator) | < 1.5 s | **real phone** (hands-on) |
| APK arm64-v8a | 44.7 MB | < 40 MB | CI / local |
| APK x86_64 | 46.8 MB | < 40 MB | CI / local |
| Memory PSS | ~97.2 MB | no regression | emulator (informational) |
| Frame stats | **not captured** (gfxinfo 1-frame on emulator) | janky < 1% | **real phone** (hands-on) |

**APK size work (the one concrete fix):** arm64 is 4.7 MB over target. Likely contributors: Flutter engine (~35 MB uncompressed), ML Kit OCR model, bundled Noto fonts (PDF), PDFium. Investigate what dominates via APK analyzer, then: (1) move optional assets (fonts/OCR model) to deferred download or `resConfigs`/ABI splits, (2) confirm `--split-per-abi` is already used, (3) re-check `isShrinkResources`. **This is the main Step 2 engineering item.**

### 2.5 Hands-on items for the user (phone required)

Frame stats (Home / History 10k / Quick Add), cold start on real hardware, real loan save/delete, real OCR scan, permission prompts, notification buttons, biometrics, Google sign-in, WhatsApp share, backup password, month-start setting change.

---

## Step 3 — New Features, RICE order ("skip what exists")

Existing dirs that already cover part of the request: `recurring_detection`, `upi_mandates`, `voice_entry`, `sms_capture`, `gst_scanner`, `bill_split`, `home_widget`. **These are skipped/audited, not rebuilt.**

Ranked remaining backlog (RICE from `docs/ROADMAP.md` §4.2), with the offline-first rule applied:

| Rank | Item | RICE | R | I | C | E(wk) | Decision |
|------|------|------|---|---|---|---|---|
| 1 | B5 Finish hi/or localisation (Sync, SMS capture, import, voice entry + native review) | 2.7 | 9 | 1.5 | 0.8 | 4.0 | **Do** — largest remaining trust item, no new permissions |
| 2 | Round-up **goal contribution streaks** (factual, no shaming) | — | — | — | — | ~1.0 | **Do** — open v2.3.0 roadmap item |
| 3 | B10 Multi-device sync pairing UX (QR/key exchange on folder sync) | 1.3 | 3 | 2.5 | 0.7 | 4.0 | **Do** — offline, privacy-preserving |
| 4 | B8 Offline shared-expense ledger / settle-up (Splitwise gap) | 0.8 | 4 | 2.0 | 0.6 | 6.0 | **Candidate** — large; confirm before starting |
| 5 | B9 Investment/MF price tracking (manual folio + optional daily NAV) | 1.0 | 4 | 2.5 | 0.6 | 6.0 | **Opt-in only** — needs network; privacy review required |
| 6 | Subscription auditor + price-hike alerts | — | 5 | 1.5 | 0.6 | 2.0 | **Candidate** — reuses recurring detection |
| 7 | Tax pack export (80C/80D/24b PDF+CSV for CA) | — | 4 | 1.5 | 0.6 | 2.0 | **Candidate** — reporting only |
| 8 | B11 Bank account aggregation (AA) | 0.9 | 9 | 3.0 | 0.4 | 12.0 | **Skip** — compliance/cost/privacy risk, offline promise |
| 9 | Gold real price feed + alerts | — | 4 | 1.5 | 0.5 | 2.0 | **Skip unless opted-in** — needs network/licensing |
| 10 | UPI share-intent entry / VPA history | — | 5 | 1.5 | 0.6 | 2.0 | **Candidate** — Android-only, no network |

**Proposed Step 3 scope (pending your call):** B5 localisation + goal streaks + sync pairing UX + subscription auditor + tax-pack export. Shared-expense ledger (B8) and MF/price items are gated on a separate confirmation. **Everything ships offline-first; no new cloud custody of plaintext.**

---

## Step 4 — Animation / UI polish

From `docs/AUDIT_STEPS_1-5.md` §3 + ROADMAP v2.2.0: most design-system and motion work is **already shipped** (AppPalette/AppChart/AppType + WCAG tests, Home redesign, Transactions sticky search, Budgets ring, Reports pager, motion audit ≤300 ms, a11y semantics/48dp/200% tests). Remaining Step 4 work is a targeted polish pass:

1. **Loans & Cards split** into two tabs under one destination (currently one screen).
2. **Quick Add polish** — visible mic/scan actions, double-submit guard, 48dp keypad semantics, last-used-account skeleton.
3. **Settings regroup** — Group: Profile / Appearance / Privacy & Security / Data / Notifications / Tools / About; build-info + encryption status; destructive-action confirmations.
4. **Icon replacement** — emoji-as-icon in Gold/category chips → Material Symbols; one icon per concept.
5. **Chart semantics** — add text summaries to donut/bars where missing; ensure 200% font and 360dp on all remaining screens.
6. **Reduce-motion / TickerMode** for offscreen tabs.

Everything ≤300 ms, all through `AppMotion.maybe`, honors `MediaQuery.disableAnimations`.

---

## Step 5 — Release v2.3.0

1. Bump `pubspec.yaml` version → **2.3.0+17**.
2. Signing fingerprint **must equal v2.2.0** (verify against `release/SIGNING.md`).
3. Build `--split-per-abi` release APKs (play + sideload), **skip Play Console**.
4. **GitHub Release** with sideload APKs (arm64/armeabi-v7a/x86_64/universal) + release notes.
5. Update `CHANGELOG.md` + `release-notes.md`.
6. Full `flutter test` with **600–900 s timeout** (suite > 300 s on this host).
7. Release-mode phone checklist (hands-on) + APK re-verify with `scripts/verify_apk.sh`.
8. Tag `v2.3.0`, push `feat/v2.3.0` → PR → merge to `main` (the only merge to main, at the end).

---

## Sequencing & gates

```
Step 2 (fixes/perf)  → PR #1  → verify on device (some hands-on)
Step 3 (features)    → PR #2  → each feature its own PR; RICE order
Step 4 (UI/motion)   → PR #3  → polish pass
Step 5 (release)     → PR #4  → tag v2.3.0, GitHub Release, merge to main
```

**Gate after Step 2:** show updated baselines (APK size, cold start) before starting Step 3. **Gate after Step 3:** RICE-scope review before Step 4. **Step 5 only after user confirms.**

**Open decisions for you (blocking):** (a) Bug 5 scope A/B/C, (b) Bug 7 period selector, (c) Step 3 feature set — especially shared-expense ledger and MF/price opt-in.
