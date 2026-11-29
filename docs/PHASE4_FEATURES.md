# Phase 4: Feature Gaps — Progress

**Status: 🟢 SMS Capture (opt-in auto-scan drafts + background RECEIVE_SMS), Net Worth, Split Bills, Recurring Detection, Tax Saver, Home-screen Widget, PDF statement import, GST invoice scanner, import presets & CSV column mapping shipped**

Phase 4 in the audit is a large backlog of India-first features. It is being
delivered one complete, tested feature at a time. This document tracks what is
done and what remains.

---

## Shipped: UPI / bank SMS Capture ✅

**Audit rank:** #1 (P0) · **Permissions:** `READ_SMS` (runtime, optional)

A read-only, **review-before-import** pipeline that turns bank and UPI payment
texts into prefilled transactions. Reachable from
**Settings → Automation → SMS capture**.

### What it does

1. **Permission on demand** — `READ_SMS` is requested only when the user
   explicitly opens SMS capture. No permission is requested at app start.
2. **Local inbox scan** — reads `Telephony.Sms.Inbox` for the last 7, 30 or
   90 days (newest first, capped at 2,000 rows). The scan runs on the platform
   thread and returns sender, body and timestamp only.
3. **On-device parsing** — a pure-Dart parser recognises debit and credit
   messages:
   - `Rs.500.00 debited … to VPA swiggy@ybl`
   - `INR 2,499.00 debited … Info: FLIPKART`
   - `Rs.5,000.00 credited … Info: SALARY`
   - `Sent Rs.200 to abc@okaxis`
   - `INR 1,234.50 spent … at SWIGGY`
   - `Payment of Rs.499 to NETFLIX was successful`
4. **Conservative rejection** — OTPs, failed/declined payments, balance-only
   messages, bill reminders and promotional cashback blasts are ignored. The
   transaction amount is taken from the first non-balance amount, so
   “Avl Bal Rs…” is never mistaken for the spend.
5. **Review queue** — each candidate shows merchant/VPA, amount, direction,
   date, sender and a masked preview of the original text. The user can
   **Add** or **Dismiss**. Nothing is inserted automatically.
6. **Reuses Quick Entry** — **Add** opens the normal Quick Entry sheet with
   amount, direction, note, date and `DataSource.sms` prefilled. The saved row
   is indistinguishable from a manual entry except for its source.
7. **Deduplication** — handled message ids are stored in SharedPreferences
   (`sms_processed_ids_v1`, capped at 2,000) so a message does not reappear
   after it is added or dismissed.
8. **Privacy mode** — amounts in the card and in the raw SMS preview are
   masked as `₹••••`.

### Opt-in auto-scan drafts

The **Settings → Automation → Auto-scan on app open** switch (off by default)
silently checks the recent inbox when the app opens or resumes. To keep that
background work safe and predictable:

- **Drafts are durable** — parsed candidates are saved as compact JSON in
  SharedPreferences (`sms_pending_candidates_v1`, capped at 200, newest first),
  so the review queue is still there on the next visit or after a restart.
- **Throttled** — the inbox is read at most once per 15 minutes on resume; a
  manual scan stamps the same clock so the badge does not immediately re-scan.
- **Permission-gated, never prompting** — auto-scan only runs if access was
  already granted. If access is revoked, saved drafts remain reviewable and an
  “Allow” card appears above them.
- **Review-before-import is unchanged** — drafts are never inserted, and Add /
  Dismiss removes both the processed id and the cached draft.
- **Badge** — the home header and the Settings SMS tile show the number of
  unreviewed drafts. Turning auto-scan off hides the scanning, not the drafts.

### Parser hardening & sender verification (v2)

Because background capture now queues **every** incoming SMS, the parser was
tightened so noisy marketing traffic never turns into a draft:

- **Promotional filtering** — messages carrying marketing language (`apply
  now`, `click here`, `unsubscribe`, `opt out`, `T&C`, `limited period`,
  `cashback offer`, `pre-approved`, `download the app`, …) are rejected even
  when they borrow a transactional verb and amount. Senders whose ids look like
  ad routes (`OFFER`, `PROMO`, `ADVERT`, `ADVT`) are rejected too.
- **Sender verification (advisory)** — a pure-Dart `SmsSenderClassifier`
  normalises the sender (upper-case, strips `+91` and `AD-`/`VK-`/`AX-`-style
  route prefixes) and recognises common Indian banks and UPI apps (HDFC, ICICI,
  SBI, Axis, Kotak, PNB, BoB, Canara, Union, IDBI, Yes, IndusInd, Federal,
  IDFC, RBL, Citibank, HSBC, DBS, Bandhan, AU, Paytm, PhonePe, Google Pay,
  Amazon Pay, BHIM, …). Unrecognised senders are **still parsed** — they are
  simply flagged with a neutral “Sender not recognised — please verify this
  message.” hint on the review card, so real small-bank alerts are never lost.
- **More verbs** — `deducted`, `charged` and `withdrew` are recognised as
  expenses alongside the existing debited/paid/sent/spent/transferred set.
- **Backwards compatible** — `senderVerified` defaults to `true` for cached
  drafts saved before this change, so upgrading never re-flags an existing
  queue.

### Files

| File | Purpose |
|------|---------|
| `android/app/src/main/AndroidManifest.xml` | `READ_SMS` permission |
| `android/app/src/main/kotlin/in/arabinda/arabinda_money/MainActivity.kt` | `in.arabinda.money/sms` channel: `hasPermission`, `requestPermission`, `readMessages` |
| `lib/features/sms_capture/sms_reader.dart` | Method-channel bridge + `SmsMessage` / `SmsReadException`; graceful no-op off Android |
| `lib/features/sms_capture/sms_parser.dart` | Pure-Dart bank/UPI parser + serializable `SmsCandidate`; promo rejection + `senderVerified` |
| `lib/features/sms_capture/sms_sender.dart` | Advisory sender classifier (known banks/UPI operators, `+91`/route-prefix normalisation) |
| `lib/features/sms_capture/sms_processed_store.dart` | Device-local processed-id set |
| `lib/features/sms_capture/sms_pending_store.dart` | Durable, capped queue of parsed drafts + scan timestamp |
| `lib/features/sms_capture/sms_scan_service.dart` | Read → parse → de-dupe → cache; cooldown; handle/clear |
| `lib/features/sms_capture/sms_capture_providers.dart` | Reader, stores, scan service + badge provider (reader overridable in tests) |
| `lib/features/sms_capture/sms_capture_screen.dart` | Permission flow, review queue, add/dismiss, cached-draft fallback |
| `lib/features/quick_entry/quick_entry_sheet.dart` | `QuickEntryPrefill`, `onSaved`, SMS source |
| `lib/features/settings/settings_screen.dart` | “Automation → SMS capture” entry + draft badge |
| `test/sms_parser_test.dart` | 25 parser tests (HDFC/ICICI/UPI/card/credit/OTP/promo/failed/balance + sender verification, promo filtering, extra verbs) |
| `test/sms_sender_test.dart` | 8 sender-classifier tests (normalise `+91`/separators, HDFC/SBI/Axis/UPI apps, unknown/numeric) |
| `test/sms_processed_store_test.dart` | 7 dedup-store tests |
| `test/sms_pending_store_test.dart` | 13 draft-queue tests (round-trip, dedupe, cap, corruption, timestamp) |
| `test/sms_scan_service_test.dart` | 14 scan/cooldown/permission/prune/mutation tests |
| `test/sms_auto_scan_badge_test.dart` | 4 badge-provider tests |
| `test/sms_capture_screen_test.dart` | 10 widget tests (permission gate, parsing, dismiss, add→save, privacy, non-Android, cached drafts) |

### Verification

- `dart analyze lib test` → **0 errors** (1 pre-existing info note in
  `bill_split_screen.dart`)
- `flutter test` → **436 / 436 passed** (includes the v2 parser-hardening suite)
- `flutter build apk --debug --target-platform=android-arm64` → **built
  successfully**

### Security & privacy notes

- **No network code** is involved; parsing and dedup are entirely local.
- Only the SMS **inbox** is queried. The app never sends, edits or deletes
  messages.
- The review queue is mandatory: there is no silent auto-insert.
- `READ_SMS` is a Play Store **sensitive/restricted permission**. A Play
  release needs a declared core-use justification (and may require an
  exception request). Sideloaded/enterprise builds are unaffected.
- Current behaviour is an **on-demand scan** (when the screen opens, on pull
  to refresh, or via the refresh button), an **opt-in on-open check** throttled
  to once per 15 minutes, and an **opt-in background `RECEIVE_SMS` receiver**
  that queues incoming messages for review (see *Background SMS Auto-capture*
  below).

---

## Shipped: Net Worth Tracker ✅

**Audit rank:** #8 (P1) · **Schema:** `NetWorthSnapshots` already existed

A monthly assets-vs-liabilities tracker with a trend chart, reachable from
**Settings → Wealth → Net worth tracker**.

### What it does

- **Monthly snapshots** — one row per `yyyy-MM-dd`; re-saving a month updates
  it (the unique index prevents duplicates).
- **Summary card** — current net worth, month-over-month delta chip
  (▲ green / ▼ red), and separate Assets / Liabilities figures.
- **Trend chart** — a custom-painted net-worth line with a gradient fill across
  all snapshots (oldest → newest).
- **History list** — every snapshot, newest first, tap to edit.
- **Add / edit / delete** — bottom sheet with a month picker and two amount
  fields; delete offers instant Undo.
- **Privacy mode** — every amount (summary, stats, history, sheet total) is
  masked as `₹••••`.

### Files

| File | Purpose |
|------|---------|
| `lib/data/repositories/net_worth_repository.dart` | `watchAll`, `getAll`, `latest`, `upsert`, `deleteById`, `restore`, `count` |
| `lib/features/net_worth/net_worth_providers.dart` | `netWorthSnapshotsProvider` (live stream) |
| `lib/features/net_worth/net_worth_screen.dart` | Screen + trend painter + add/edit sheet |
| `lib/data/providers.dart` | `netWorthRepoProvider` |
| `lib/features/settings/settings_screen.dart` | “Wealth” section entry |
| `test/net_worth_repository_test.dart` | 6 repository tests |
| `test/net_worth_screen_test.dart` | 4 widget tests (empty, render, privacy, sheet) |

---

## Shipped: Split Bills / Group Expenses ✅

**Audit rank:** #3 (P0) · **Schema:** `BillSplits` + `BillSplitMembers` already existed

Share a restaurant bill, trip cost or subscription with friends and track who
has settled up. Reachable from **Settings → Wealth → Split bills**.

### What it does

- **Create a split** — title, date, total amount, optional paying account and
  note.
- **Members & shares** — at least two members, each with an integer-paise
  share. Saving is blocked until the shares add up to the total exactly, so a
  split can never be silently short or over.
- **Settlement progress** — each split expands to “N of M paid”, a progress bar,
  and every member’s share plus paid/settled state.
- **Edit / delete** — the editor reloads existing members; deleting a split
  removes its member rows too.
- **Privacy mode** — totals, shares and progress amounts are rendered through
  `AmountText`, so they mask as `₹••••`.

### Files

| File | Purpose |
|------|---------|
| `lib/data/repositories/bill_split_repository.dart` | `watchAll`, `getAll`, `byId`, `watchById`, `watchMembers`, `getMembers`, upsert/delete with members |
| `lib/features/bill_split/bill_split_providers.dart` | Live split list + per-split member stream |
| `lib/features/bill_split/bill_split_screen.dart` | List, expansion tiles, create/edit sheet, member rows |
| `lib/features/settings/settings_screen.dart` | “Wealth” section entry |
| `test/bill_split_repository_test.dart` | Repository tests |
| `test/bill_split_screen_test.dart` | Widget tests |

---

## Shipped: Recurring Bill Detection ✅

**Audit rank:** #4 (P1) · **Schema:** none — pure-Dart over existing transactions

Finds subscriptions and bills that repeat, then offers a one-tap Reminder.
Reachable from **Settings → Automation → Recurring bill detection**.

### What it does

- **Pattern mining** — groups expense transactions by merchant, category and
  approximate amount, then infers a `Frequency` (daily / weekly / monthly /
  yearly) plus interval from the gaps between dates.
- **Confidence gate** — needs at least 3 occurrences and a confidence ≥ 0.6;
  amount tolerance is configurable (default 5%).
- **Predictions** — shows the next predicted dates and the occurrence count so
  the suggestion is explainable.
- **Create reminder** — maps the merchant to a suitable `ReminderKind` (rent,
  subscription, insurance, SIP, bill, custom).
- **Scan again** — re-runs detection on demand; a friendly empty state appears
  when nothing repeats.
- **Privacy mode** — the recurring amount is masked.

### Fix included

`TransactionRepository.inRange` uses an **exclusive** upper bound. The detector
previously passed today’s key as the end, which silently excluded every
transaction dated today — so a pattern whose newest hit was today was missed.
The window now ends one day past today.

### Files

| File | Purpose |
|------|---------|
| `lib/data/repositories/recurring_detection_service.dart` | Grouping, cadence inference, confidence, reminder mapping |
| `lib/features/recurring_detection/recurring_detection_providers.dart` | Patterns `FutureProvider` + actions controller |
| `lib/features/recurring_detection/recurring_detection_screen.dart` | List, empty state, create-reminder action |
| `lib/data/providers.dart` | `recurringDetectionProvider` |
| `test/recurring_detection_service_test.dart` | 7 service tests (monthly, weekly, variance, rejection, predictions, reminder kind) |
| `test/recurring_detection_screen_test.dart` | 4 widget tests (empty, render, refresh, privacy) |

---

## Shipped: Tax-saver Dashboard (80C / 80D / 24b) ✅

**Audit rank:** #5 · **Schema:** none — reuses `Transactions` + `Categories`

An India-first yearly view of the three most common deductions, built entirely
from transactions already on the device. Reachable from
**Settings → Wealth → Tax saver**.

### What it does

- **Financial-year selector** — current FY plus the two previous, using the
  Indian FY (April 1 → March 31).
- **Keyword classification** — every expense is matched (lowercased) against its
  category name, merchant and note:
  - **24(b)** — home/housing/mortgage loan **interest**. Requires an explicit
    “interest” mention; a plain home-loan payment is treated as principal.
  - **80D** — health/medical insurance, mediclaim, and known insurers.
  - **80C** — PPF, ELSS, LIC, EPF/VPF, NSC, Sukanya, tuition/school/college fees,
    ULIP, tax-saver FD, and home-loan **principal**.
- **Statutory caps** — 80C ₹1,50,000 · 80D ₹25,000 · 24(b) ₹2,00,000. The
  claimed figure is capped at each limit while the raw contribution is still
  shown, so over-investing is visible rather than silently clipped.
- **Section cards** — utilisation bar (amber from 80%, red past the cap),
  claimed vs limit, remaining head-room, and up to six contribution lines with
  transaction counts.
- **Summary card** — total deductible (sum of the *capped* claims) against the
  combined head-room.
- **Empty hint + disclaimer** — explains which categories feed the dashboard and
  reminds the user to verify figures with a CA before filing.
- **Privacy mode** — every figure goes through `AmountText` (`₹••••`).

Classification is intentionally conservative and only *suggests* a section; it
never edits or tags a transaction.

### Files

| File | Purpose |
|------|---------|
| `lib/data/repositories/tax_saver_service.dart` | `TaxSection`, FY helpers, keyword `classify`, `summarize`, `compute` |
| `lib/features/tax_saver/tax_saver_providers.dart` | FY `NotifierProvider`, FY options, summary `FutureProvider` |
| `lib/features/tax_saver/tax_saver_screen.dart` | Summary card, section cards, FY menu, empty hint, disclaimer |
| `lib/data/providers.dart` | `taxSaverProvider` |
| `lib/features/settings/settings_screen.dart` | “Wealth” section entry |
| `test/tax_saver_service_test.dart` | 13 tests (FY boundaries, classification, capping, aggregation, compute) |
| `test/tax_saver_screen_test.dart` | 4 widget tests (empty, contributions, privacy, FY switch) |

### Verification

- `dart analyze` → **0 errors** (4 pre-existing info notes: one
  `use_build_context_synchronously`, three `avoid_print` in `tool/`).
- `flutter test` → **326 / 326 passed** (298 prior + 28 new).
- `flutter pub get` resolves; `intl` is pinned to `^0.20.2` to match the Flutter
  SDK’s `flutter_localizations` requirement.

---

## Shipped: Home-screen Widget ✅

**Goal:** see this month’s spend, received income and savings without unlocking
the phone.

### What it does

A native Android `AppWidgetProvider` renders a 4-figure snapshot: month label,
amount spent, income received, and net saved. Values follow the same Indian
grouping/lakh-crore formatting as the in-app `AmountText`.

- **Dart owns the numbers.** `HomeWidgetService` maps the live
  `homeSummaryProvider` into a small `MoneyWidgetData` payload and pushes JSON
  over the `in.arabinda.money/widget` channel. The widget never opens the
  database.
- **Published on every change.** The shell republishes on first frame, on each
  `homeSummaryProvider` emission (new/edited transactions), on privacy toggles,
  and on app resume. A 30-minute `updatePeriodMillis` is the fallback.
- **Privacy-aware.** In privacy mode the widget prints `₹••••` for every figure,
  matching the rest of the app. Toggling privacy republishes immediately.
- **Resilient.** The provider keeps the last payload in its own prefs
  (`money_widget` → `data`), so it still renders correct values when the Flutter
  engine is gone. Corrupt payloads fall back to `—` placeholders.
- **Discoverable.** Settings → Appearance → **Home-screen widget** seeds the
  latest data and calls the launcher’s pin prompt (`requestPinAppWidget`, API
  26+). Launchers without pin support get a hint to use the widget picker.
  Tapping the widget opens `MainActivity`.

### Files

| File | Purpose |
|------|---------|
| `lib/features/home_widget/home_widget_service.dart` | `MoneyWidgetData`, `WidgetBridge`, `MethodChannelWidgetBridge`, `HomeWidgetService` (publish + pin) |
| `lib/features/home_widget/home_widget_providers.dart` | `widgetBridgeProvider`, `homeWidgetServiceProvider` |
| `lib/features/shell/app_shell.dart` | Publish on summary/privacy change, resume, first frame |
| `lib/features/settings/settings_screen.dart` | Appearance tile that seeds data and requests a pin |
| `android/.../MoneyWidgetProvider.kt` | `RemoteViews` render, Indian money formatting, privacy mask, tap intent |
| `android/.../MainActivity.kt` | `in.arabinda.money/widget` channel: `update`, `isSupported`, `requestPin` |
| `android/.../res/layout/money_widget.xml` | Widget layout (month, spent, received, saved) |
| `android/.../res/drawable/widget_background.xml` | Rounded card background |
| `android/.../res/xml/money_widget_info.xml` | Widget metadata, 30-minute refresh |
| `android/.../res/values[-night]/colors.xml` | Day/night widget palette |
| `android/.../AndroidManifest.xml` | `MoneyWidgetProvider` receiver registration |
| `test/home_widget_service_test.dart` | 11 tests (mapping, savings, privacy, JSON keys, publish, pin delegation/fallback) |

### Verification

- `dart analyze lib test` → **0 errors** (1 pre-existing info note in
  `bill_split_screen.dart`).
- `flutter test` → **372 / 372 passed** (361 prior + 11 new).
- `flutter build apk --debug --target-platform=android-arm64` → **built
  successfully** (validates the provider, layout, resources and channel).

---

## Shipped: Bank Statement PDF Import ✅

**Goal:** reconcile a month without retyping it. The app reads the text layer of
a bank statement PDF entirely on-device and feeds the existing
review-before-import pipeline.

### What it does

- **On-device, dependency-free extraction.** A compact pure-Dart reader walks
  the PDF for streams, inflates `FlateDecode` content with the platform zlib
  codec, replays text operators (`Tj`, `TJ`, `'`, `"`) and turns positioning
  into spaces and line breaks. No PDF SDK, no new package, no network.
- **Forgiving statement parser.** Recognises `dd/mm/yy`, `dd-mm-yyyy`,
  `dd Mon yyyy`, `dd Mon yy` and ISO dates (with optional row numbers),
  decimal and lakh-grouped amounts, running balances, and debit/credit
  narration keywords. Rows that wrap across printed lines or print the
  narration after the amounts are handled.
- **Same preview as CSV.** Parsed rows are converted to the app's CSV shape and
  handed to `CsvImportService`, so duplicate detection, category matching and
  the insert transaction are shared. Nothing is written until the user taps
  **Import**.
- **Pick the account first.** The sheet asks which account the statement
  belongs to and rebuilds the preview when it changes, so a statement is never
  silently attributed to the wrong account.
- **Honest limits.** Scanned/image-only PDFs and exotic font encodings produce a
  clear message suggesting a CSV export instead of importing garbage.
- **Privacy.** Extraction, parsing, preview and save all stay on the phone.

### Files

| File | Purpose |
|------|---------|
| `lib/features/import/pdf_text_extractor.dart` | Stream walk, Flate inflate, text-operator replay, line/space shaping, friendly failures |
| `lib/features/import/statement_text_parser.dart` | Date/amount/kind parsing, merchant cleanup, CSV adapter |
| `lib/features/import/pdf_import_service.dart` | PDF → rows → `CsvImportPlan` against the chosen account |
| `lib/features/import/pdf_import_sheet.dart` | Account picker, PDF picker, preview stats, duplicate toggle, import |
| `lib/features/settings/settings_screen.dart` | “Data → Import bank statement (PDF)” entry |
| `test/pdf_text_extractor_test.dart` | 6 tests (compressed/uncompressed, line shaping, blank/non-PDF) |
| `test/statement_text_parser_test.dart` | 14 tests (date styles, amounts, credits, wrapped rows, noise, CSV shape) |
| `test/pdf_import_service_test.dart` | 5 tests (import, dedupe, unknown account, no matches, non-PDF) |
| `test/pdf_import_sheet_test.dart` | 2 widget tests (sheet content, account selection) |

### Verification

- `dart analyze lib test` → **0 errors** (1 pre-existing info note in
  `bill_split_screen.dart`).
- `flutter test` → **399 / 399 passed** (372 prior + 27 new).
- `flutter build apk --debug --target-platform=android-arm64` → **built
  successfully**.

---

## Shipped: GST Invoice Scanner ✅

**Audit rank:** #7 · **Schema:** none — reuses `Transactions`, `Categories`,
`QuickEntrySheet` and `DataSource.import`

Photograph a GST invoice and the app reads it **on the device**, pulls out the
GSTIN, HSN/SAC, invoice number/date and tax amounts, then hands a draft to the
normal Quick Entry sheet for review. Reachable from
**Settings → Automation → GST invoice scanner**.

### What it does

1. **Camera or gallery** — `image_picker` opens the system camera intent or the
   Android photo picker (no `CAMERA`/storage permission is declared or
   requested). The chosen photo is shown with **Retake / Rechoose** and a
   **Re-scan** action in the app bar.
2. **On-device OCR** — Google ML Kit text recognition (Latin script) reads the
   image entirely on the device; the image and extracted text are never
   uploaded. OCR is gated to Android/iOS and surfaces a friendly error
   elsewhere.
3. **Forgiving parser** — a pure-Dart parser normalises the text (uppercase,
   border/bullet clean-up, whitespace collapse) and then:
   - **GSTIN** — matches labelled `GSTIN` / `GST IN` / `GST NO`, validates the
     2-digit state code (01–38) and the PAN-shaped middle
     (`AAAAA9999A`), and falls back to scanning for any 15-character candidate.
   - **HSN / SAC** — 4–8 digits after `HSN`/`SAC`.
   - **Invoice number & date** — `Invoice No` / `Inv` / `Bill`, plus `dd/mm/yy`,
     `dd-mm-yyyy`, `dd.mm.yyyy` and the standalone-date fallback.
   - **Amounts** — taxable value, CGST, SGST, IGST, total GST and grand total,
     accepting `Rs`/`INR`/`₹`, lakh grouping (`1,00,000`) and paise
     (`12,34,567.89`).
   - **Supply type** — derives `intra-state` from CGST+SGST or `inter-state`
     from IGST.
4. **Review before save** — every recognised field is shown as a chip
   (GSTIN, HSN/SAC, invoice #, date, supply, taxable, each tax, total). Nothing
   is written until the user taps **Add as expense**.
5. **Reuses Quick Entry** — the parsed invoice becomes a `QuickEntryPrefill`
   (`grand total → total GST → taxable` as the amount, expense kind, invoice
   date, and a note summarising GSTIN/HSN/invoice/supply) with
   `DataSource.import`. The saved row behaves exactly like a CSV/PDF import.
6. **Privacy mode** — monetary chips mask to `₹••••`; the amounts use the shared
   `Money` formatter so Indian grouping matches the rest of the app.
7. **Honest empty/error states** — “No invoice data found” suggests a clearer
   photo; OCR failures explain how to retry.

Parsing is heuristic by design: it *suggests* fields from noisy OCR and never
edits an existing transaction.

### Files

| File | Purpose |
|------|---------|
| `lib/features/gst_scanner/gst_invoice_parser.dart` | `GstInvoice` + forgiving pure-Dart parser + `invoiceToPrefill` adapter |
| `lib/features/gst_scanner/gst_ocr_service.dart` | ML Kit Latin-script recogniser (file/bytes), mobile-only guard |
| `lib/features/gst_scanner/gst_scan_service.dart` | OCR → parse pipeline + `gstScanServiceProvider` |
| `lib/features/gst_scanner/gst_scan_screen.dart` | Camera/gallery pick, preview, parsed-field review, add-as-expense |
| `lib/features/settings/settings_screen.dart` | “Automation → GST invoice scanner” entry |
| `pubspec.yaml` | `google_mlkit_text_recognition`, `image_picker` |
| `test/gst_invoice_parser_test.dart` | 9 tests (fields, intra/inter-state, lakh/paise, GSTIN fallback & state validation, missing fields, prefill) |

### Verification

- `dart analyze lib test` → **0 errors**, and `dart analyze lib/features/gst_scanner`
  → **No issues found**.
- `flutter test` → **408 / 408 passed** (399 prior + 9 new).
- `flutter build apk --debug --target-platform=android-arm64` → **built
  successfully** (validates the ML Kit native dependency and `image_picker`).

### Limitations

- Latin script only; handwritten bills and non-English invoices are not read.
- OCR quality depends on lighting/focus; fields can be missed or mis-read — the
  review step is mandatory for that reason.
- Line-item tables, per-item HSN splits, IGST/CGST rate math and ITC
  reconciliation are out of scope for this slice.

---

## Shipped: Background SMS Auto-capture ✅

**Audit rank:** #1 continuation (P0) · **Permissions:** `RECEIVE_SMS` (runtime, opt-in, restricted)

Extends the existing on-demand SMS capture with a native `BroadcastReceiver` that
queues incoming bank/UPI texts even when the app is closed. The user still
reviews every draft before anything is saved — the background queue only feeds
the same review screen.

### What it does

1. **Native queue** — `SmsReceiver.kt` receives `SMS_RECEIVED` broadcasts,
   extracts sender, body and timestamp, de-duplicates by sender+body+timestamp
   hash, and stores up to 200 raw messages in app-private SharedPreferences
   (`in.arabinda.money.sms_queue`).
2. **Dart drain on resume** — when the app resumes and **Background SMS
   capture** is enabled in Settings, the queue is drained, parsed by the existing
   `SmsTransactionParser`, merged into the same `SmsPendingStore`, and the native
   queue is cleared.
3. **Same review queue** — background candidates appear alongside manual/auto-scan
   drafts in **Settings → Automation → SMS capture**. Add / Dismiss work
   identically.
4. **Opt-in, separate toggle** — **Settings → Automation → Background SMS
   capture** is distinct from **Auto-scan on app open**. It requests
   `RECEIVE_SMS` at enable time and explains the permission is restricted on
   Play Store.
5. **No auto-insert** — the background path only populates the pending store.
   Nothing is committed without an explicit Add.
6. **Privacy mode** — amounts in the review card and raw preview are masked as
   `₹••••`.

### Files

| File | Purpose |
|------|---------|
| `android/app/src/main/AndroidManifest.xml` | `RECEIVE_SMS` permission + `SmsReceiver` declaration |
| `android/app/src/main/kotlin/in/arabinda/arabinda_money/SmsReceiver.kt` | BroadcastReceiver → native SharedPreferences queue |
| `android/app/src/main/kotlin/in/arabinda/arabinda_money/MainActivity.kt` | SMS channel extended: `hasReceivePermission`, `requestReceivePermission`, `readPendingMessages`, `clearPendingMessages` |
| `lib/features/sms_capture/sms_reader.dart` | `hasReceivePermission`, `requestReceivePermission`, `readPending`, `drainPending` |
| `lib/features/sms_capture/sms_scan_service.dart` | `drainIncoming()` parses + dedups + merges into pending store |
| `lib/features/sms_capture/sms_capture_providers.dart` | `smsBackgroundCaptureProvider` invalidated on resume |
| `lib/features/settings/theme_controller.dart` | `ThemeSettings.smsBackgroundCapture` + setter |
| `lib/data/prefs/settings_store.dart` | `smsBackgroundCapture` persistence key |
| `lib/features/shell/app_shell.dart` | `_maybeAutoScan()` invalidates background provider on resume |
| `lib/features/settings/settings_screen.dart` | Toggle in Automation section with permission request + explanation |
| `test/sms_scan_service_test.dart` | +8 `drainIncoming` tests (parse, OTP/dup skip, handled skip, merge, permission/unsupported guards, empty queue, no auto-insert) |
| `test/sms_auto_scan_badge_test.dart` | +4 `smsBackgroundCaptureProvider` tests (disabled, no permission, enabled drain, disabled-but-counts) |

### Verification

- `dart analyze lib test` → **0 errors** (1 pre-existing info note in
  `bill_split_screen.dart`)
- `flutter test` → **420 / 420 passed** (408 prior + 12 new)
- `flutter build apk --debug --target-platform=android-arm64` → **built
  successfully**

### Security & privacy notes

- **No network code** — queue, parse, review all stay on the device.
- **Review-before-import is mandatory** — background queue only seeds the
  pending store; the user must tap Add for any transaction to be written.
- `RECEIVE_SMS` is a Play Store **restricted permission** (signature|
  privileged on modern Android; requires a core-use justification and
  Google approval for Play distribution). Sideloaded/enterprise builds are
  unaffected.
- The receiver is exported with `android:permission="android.permission.BROADCAST_SMS"`
  so only the system can deliver broadcasts.
- Queue is capped at 200 messages and de-duplicated; the native queue is
  cleared after a successful drain.

---

## Shipped: SMS Sender Allow-List (User-Configurable) ✅

**Audit rank:** #1 continuation (P0) · **Pure Dart** (no new native code, no new permissions)

The advisory sender verification shipped in the parser-hardening slice
(`SmsSenderClassifier`) recognises common banks and UPI apps. Small banks,
wallets, or new senders fall through as "unverified" — which is safe but noisy.
This slice lets the user explicitly **trust** or **block** any sender, turning
the advisory hint into a real filter.

### What it does

1. **Device-local allow/block list** — `SmsSenderAllowListStore` keeps up to
   500 user decisions in SharedPreferences (`sms_sender_allowlist_v1`).
   Keys are normalised the same way as the classifier (upper-case, strip `+91`,
   route prefixes like `AD-`, `VK-`, `AX-`).
2. **Review-card actions** — when a candidate comes from an unverified sender,
   the card now shows:
   - **Trust sender** — future messages from this sender are treated as
     verified (green badge, no warning).
   - **Block sender** — future messages from this sender are silently dropped
     (not even queued). If the user blocks a sender that already has a
     candidate in the queue, that candidate is dismissed immediately.
   - **Remove trust / Unblock** — reverses a previous decision.
3. **Parser integration** — `SmsTransactionParser.parseWithAllowList()` checks
   the list before accepting a message:
   - `block` → reject entirely (message never appears in the queue).
   - `allow` → force `senderVerified = true` (overrides classifier).
   - `unknown` → classifier decides as before.
4. **Persistence** — decisions survive app restarts, backups, and upgrades.
5. **Badge refresh** — Trust/Block/Unblock/Remove-trust invalidate the
   auto-scan and background-capture providers so the home badge and queue
   update instantly.

### Files

| File | Purpose |
|------|---------|
| `lib/features/sms_capture/sms_sender_allow_list.dart` | `SmsSenderAllowListStore` + `SmsSenderAction` + `SmsSenderEntry` (JSON, capped 500) |
| `lib/features/sms_capture/sms_parser.dart` | `parseWithAllowList()` — respects user allow/block |
| `lib/features/sms_capture/sms_scan_service.dart` | Threads `allowList` through `scan()` and `drainIncoming()` |
| `lib/features/sms_capture/sms_capture_providers.dart` | `smsSenderAllowListProvider` + injected into `smsScanServiceProvider` |
| `lib/features/sms_capture/sms_capture_screen.dart` | Trust / Block / Remove-trust / Unblock buttons on unverified cards |
| `test/sms_sender_allow_list_test.dart` | 10 tests (normalise, set/clear action, block overrides parser, allow overrides classifier, cap, badge invalidation) |

### Verification

- `dart analyze lib test` → **0 errors** (1 pre-existing info note in
  `bill_split_screen.dart`)
- `flutter test` → **446 / 446 passed** (436 prior + 10 new)
- `flutter build apk --debug --target-platform=android-arm64` → **built
  successfully**

### Security & privacy notes

- **Pure Dart** — no new native code, no new Android permissions.
- **User intent is explicit** — nothing is auto-trusted; the user must tap
  "Trust sender" on a reviewed candidate.
- **Block is silent** — a blocked sender's messages never reach the pending
  store, so there is no chance of accidental Add.
- **Decisions stay on-device** — the allow list is stored in app-private
  SharedPreferences, never exported or uploaded.

---

## Shipped: GST Scanner Hardening ✅

**Audit rank:** #7 continuation (P0) · **Pure Dart** (no new native code, no new permissions)

The original GST invoice scanner extracted header-level fields (GSTIN, HSN/SAC, invoice number/date, CGST/SGST/IGST totals, grand total). This slice adds **line-item table parsing** so each product/service row is captured with its own HSN/SAC, taxable amount, per-line tax breakdown (CGST/SGST/IGST with computed rates), and exempt detection — enabling ITC reconciliation.

### What it does

1. **Line-item model** — `GstInvoiceLineItem` captures:
   - `description` — product/service name
   - `quantity` & `unit` — e.g., `1 NOS`, `2 HRS`
   - `rateMinor` — per-unit rate in paise
   - `hsnSac` — per-line HSN/SAC code
   - `taxableAmountMinor` — line taxable value
   - `cgstMinor`, `sgstMinor`, `igstMinor` — per-line tax in paise
   - `cgstRate`, `sgstRate`, `igstRate` — computed GST rates (e.g., 9.0, 18.0)
   - `isExempt` — true if line is GST-exempt (NIL/ZERO RATED/EXEMPT)
   - `hasTax` — true if any tax field is present (including 0% tax)
   - `supplyType` — `intra-state` / `inter-state` / `exempt`
   - `totalAmountMinor` — taxable + tax total

2. **Robust heuristic parsing** — OCR collapses table whitespace into a single
   space, so column positions don't align. The parser:
   - Detects table headers by keyword density (≥3 of: DESCRIPTION/ITEM/PARTICULARS, HSN/SAC, QTY/QUANTITY, UNIT/UOM, RATE/PRICE, TAXABLE/VALUE/AMT, CGST, SGST, IGST, TOTAL)
   - Analyzes header structure to determine column order (left-to-right by keyword position)
   - Parses rows after the header until a totals line is hit (TAXABLE VALUE, CGST:, SGST:, IGST:, GRAND TOTAL, ROUND OFF, etc.)
   - For each row: splits tokens by whitespace, finds where numeric columns start, treats leading text as description, then maps numeric tokens to expected columns based on header structure
   - Extracts HSN/SAC from line regex (`HSN:`/`SAC:` prefix) or from numeric tokens if 4-8 digit integer
   - Detects exempt lines via keywords (EXEMPT, NIL, ZERO RATED, NON-GST, NO GST) and clears tax fields for exempt lines
   - Handles 0.00 tax amounts as explicit 0% tax (not missing), so `hasTax` is true for 0% lines but false for exempt lines

3. **Invoice-level sums from line items** — `GstInvoice` gets:
   - `lineItemsTaxableSum`, `lineItemsCgstSum`, `lineItemsSgstSum`, `lineItemsIgstSum`
   - Cross-check against header totals for validation

4. **Prefill enrichment** — `invoiceToPrefill()` now includes line-item summary in the note: "N taxable line(s) · M exempt line(s) · HSN: X, Y"

5. **Privacy mode** — all line-item amounts go through `AmountText` masking.

### Files

| File | Purpose |
|------|---------|
| `lib/features/gst_scanner/gst_invoice_parser.dart` | `GstInvoiceLineItem`, `_parseLineItems`, `_analyzeHeaderStructure`, `_parseLineItemHeuristic`, `_isExemptLine`, per-line tax rate computation |
| `test/gst_invoice_parser_test.dart` | 18 tests (9 original + 9 line-item: intra-state CGST/SGST, inter-state IGST, mixed taxable/exempt, per-line HSN, no-table fallback, total amounts, exempt line, prefill summary) |

### Verification

- `dart analyze lib test` → **0 errors** (1 pre-existing info note in `bill_split_screen.dart`)
- `flutter test` → **461 / 461 passed** (446 prior + 15 new line-item tests)
- `flutter build apk --debug --target-platform=android-arm64` → **built successfully**

### Limitations

- Heuristic parsing works best with standard GST invoice layouts. Highly custom table formats may not be recognised.
- Unit column (NOS, PCS, HRS, MTR, etc.) is not captured in the current heuristic (description absorbs it).
- Handwritten invoices or non-Latin scripts are not supported (ML Kit Latin script only).

---

## Shipped: PDF Import Hardening ✅

**Audit rank:** #2 continuation (P0) · **Pure Dart + flutter_pdf_text** (no new native code, no new permissions)

The original PDF import used a custom pure-Dart FlateDecode extractor that works for most bank statements but cannot handle password-protected PDFs or exotic font encodings. This slice adds a fallback chain using `flutter_pdf_text` (which wraps Android PdfBox and iOS PDFKit) so encrypted and hard-to-read PDFs are supported.

### What it does

1. **Fallback extraction chain** — `PdfTextExtractor.extract()` now tries:
   - **Fast custom extractor** (FlateDecode streams, pure Dart, zero dependencies) — works for most standard bank statement PDFs.
   - **`flutter_pdf_text` fallback** — handles password-protected PDFs, encrypted documents, and exotic font encodings that the custom extractor cannot read.

2. **Password-protected PDF support** — when the custom extractor fails and the PDF appears encrypted, the UI prompts for a password via a secure dialog. The password is passed only to the on-device extractor and is never stored or logged.

3. **Proper error messages** — distinct exceptions guide the user:
   - `PdfPasswordException` → "This PDF is password-protected. Please provide the password to import it."
   - `PdfTextException` with "No selectable text" → "If this is a scanned PDF, export a CSV from your bank and import that instead."
   - `PdfTextException` with "font encoding" → "This statement uses a font encoding the app cannot read yet. Export a CSV from your bank and import that instead."

4. **Encryption detection** — `PdfTextExtractor.isEncrypted(bytes)` scans for `/Encrypt`, `/Filter/Standard`, and `/V /R /P` markers so encrypted PDFs go straight to `flutter_pdf_text` without wasting time on the custom extractor.

5. **Temporary file handling** — `flutter_pdf_text` requires a file path. The extractor writes the PDF bytes to a secure temporary file (`Directory.systemTemp`), reads the text, and cleans up the temp directory immediately.

6. **Privacy & offline** — extraction, parsing, and preview all stay on the device. No network, no data leaves the phone.

### Files

| File | Purpose |
|------|---------|
| `lib/features/import/pdf_text_extractor.dart` | Fallback chain (custom → flutter_pdf_text), password support, encryption detection, temp file cleanup |
| `lib/features/import/pdf_import_service.dart` | Accepts optional `password` parameter, throws `PdfPasswordException` |
| `lib/features/import/pdf_import_sheet.dart` | Shows password dialog on `PdfPasswordException` |
| `test/pdf_text_extractor_test.dart` | 6 tests (compressed/uncompressed, line shaping, blank/non-PDF, empty bytes) |
| `pubspec.yaml` | Added `flutter_pdf_text: ^0.9.0` dependency |

### Verification

- `dart analyze lib test` → **0 errors** (1 pre-existing info note in `bill_split_screen.dart`)
- `flutter test` → **460 / 460 passed** (446 prior + 6 pdf_text_extractor + 8 pdf_import_service/sheet)
- `flutter build apk --debug --target-platform=android-arm64` → **built successfully** (validates `flutter_pdf_text` native dependency)

### Security & privacy notes

- **Password is transient** — passed only to the extractor, never persisted, never logged.
- **Temp files cleaned up** — the temporary PDF file and directory are deleted immediately after extraction.
- **Offline-first** — `flutter_pdf_text` uses on-device PdfBox (Android) / PDFKit (iOS); no network call.
- **Review-before-import unchanged** — password unlock only enables text extraction; the user still reviews every row before import.

---

## Shipped: Import Presets & Column Mapping ✅

**Audit rank:** #2 continuation (P0) · **Pure Dart + SharedPreferences** (no new native code, no new permissions, no schema change)

Statement import already handled the app's own export shape. This slice makes
unusual bank exports first-class: pick a saved bank layout for PDFs, and map any
CSV's columns once, then reuse that mapping forever.

### Bank layout presets (PDF)

- **Built-in presets** for HDFC, ICICI, SBI, Axis, Kotak, RBL, Federal and a
  generic auto-detect layout. Each preset carries its own date patterns,
  credit/debit keyword sets, skip keywords, narration position and merchant
  pattern.
- **Wired into the parser** — `StatementTextParser` now accepts a
  `BankLayoutPreset` and uses it for date matching, kind detection, header/noise
  skipping and merchant extraction.
- **Chosen in the import sheet** — a "Bank layout" dropdown rebuilds the preview
  when changed, so a statement is parsed with the selected bank's rules before
  anything is imported.
- **Custom layouts are stored device-locally** in SharedPreferences
  (`bank_layout_presets_v1`); built-ins can never be overwritten or deleted.

### CSV mapping presets

- **Built-in mappings** for the app's own export plus HDFC/ICICI/SBI/Axis/Kotak
  statement shapes and a generic four-column layout.
- **Column-mapping editor** — a bottom sheet that shows the file's real header
  labels and lets the user assign Date, Type, Amount, Account, Category,
  To-account, Note and Merchant columns, choose the date format, and toggle
  "first row is a header".
- **Save / edit / delete** — a mapping can be named and saved as a custom preset,
  edited later, or deleted (with confirmation). Custom presets are ordered
  newest-first ahead of the built-ins.
- **Header semantics fixed** — `CsvImportService` now honours each preset's
  `hasHeader` flag (header-less presets start at row 0) while the default
  auto-detect path still skips the header row.
- **Overflow fix** — both preset dropdowns now use `isExpanded` + ellipsis so
  long bank names never overflow a 360 dp phone.

### Files

| File | Purpose |
|------|---------|
| `lib/features/import/bank_layout_presets.dart` | `BankLayoutPreset`, built-in bank layouts, device-local store |
| `lib/features/import/csv_mapping_presets.dart` | `CsvMappingPreset`, built-in CSV mappings, device-local store |
| `lib/features/import/csv_mapping_editor.dart` | Column-mapping bottom sheet (save/edit/delete, header toggle, date format) |
| `lib/features/import/statement_text_parser.dart` | Preset-driven date/kind/skip/merchant parsing |
| `lib/features/import/csv_import_service.dart` | Preset column indices, `hasHeader` start row, `columnLabels()` helper |
| `lib/features/import/csv_import_sheet.dart` | Preset dropdown + "Customise columns" action |
| `lib/features/import/pdf_import_sheet.dart` | Bank-layout dropdown wired to the preview |
| `lib/data/providers.dart` | Both preset stores use the shared `prefsProvider` |
| `test/csv_mapping_presets_test.dart` | 7 store tests (defaults, save/update/delete, built-in protection, corruption, ordering) |
| `test/csv_mapping_editor_test.dart` | 3 widget tests (save, validation, delete with confirmation) |
| `test/csv_import_service_test.dart` | +2 tests (header-less custom mapping, header labels) |

### Verification

- `dart analyze lib test` → **0 errors / 0 warnings** (4 pre-existing info notes:
  one `use_build_context_synchronously`, three `avoid_print` in `tool/`).
- `flutter test` → **472 / 472 passed** (460 prior + 12 new).
- `flutter build apk --debug` → **built and installed on the emulator**.

### Privacy notes

- Presets are pure metadata (column indices, keywords, date formats) stored in
  app-private SharedPreferences; no statement text, amounts or merchant names
  are persisted by the preset layer.
- Import still writes nothing until the user taps **Import** in the preview.

---

## Shipped: Voice entry v2 ✅

**Audit rank:** #10 (P2) — **Schema:** none (reuses `Transactions`,
`Categories`, `Accounts` and `QuickEntrySheet`)

Speak a transaction and the app transcribes it **on the device**, parses the
amount, kind, category and account, then shows a preview you can save in one tap
or send to Quick Entry for edits.

### What it does

1. **Hands-free capture** — long-press the floating **+** button on any tab to
   open Voice Entry. A pulsing mic shows the live state.
2. **On-device recognition** — uses the platform speech recogniser
   (`speech_to_text`). Recognition runs offline when an offline language pack is
   installed (Android) or on-device recognition is available (iOS); the
   transaction parsing is always local. Locale defaults to Indian English
   (`en_IN`) and falls back to any available English locale.
3. **Smart parsing** — understands common phrasings:
   - `spent 250 on groceries via UPI` → expense ₹250, category **Groceries**,
     account **UPI**
   - `received 5000 salary` → income ₹5,000, category **Salary**
   - `paid 1200 rent via HDFC` → expense ₹1,200, category **Rent**, account
     **HDFC**
   - `transfer 2000 to savings` → transfer ₹2,000, to account **Savings**
   - Handles `₹`, `Rs`, `rupees`, Indian grouping (`1,250.50`) and bare amounts
     (defaults to expense).
4. **Review before save** — the preview shows the parsed kind, amount, category,
   account and note. **Save** writes the transaction with `DataSource.voice`;
   **Edit** opens the normal Quick Entry sheet prefilled with the same values.
5. **Graceful degradation** — if no recogniser or language pack is available the
   sheet explains how to enable it instead of failing silently.

### Files

| File | Purpose |
|------|---------|
| `lib/features/voice_entry/voice_entry_service.dart` | `SpeechToText` wrapper + pure-Dart `parseTransaction()` |
| `lib/features/voice_entry/voice_entry_providers.dart` | Service/controller providers (Riverpod `Notifier`) |
| `lib/features/voice_entry/voice_entry_sheet.dart` | Bottom sheet UI, live transcript, parsed preview, save/edit |
| `lib/features/shell/app_shell.dart` | Long-press FAB → Voice Entry |
| `lib/domain/models/enums.dart` | Appended `DataSource.voice` (index-stable) |
| `android/app/src/main/AndroidManifest.xml` | `RECORD_AUDIO` + speech-service query |
| `test/voice_entry_parser_test.dart` | 10 parser tests (expense, income, transfer, decimals, invalid input) |

### Verification

- `dart analyze` — 0 errors / 0 warnings (4 pre-existing infos elsewhere).
- `flutter test` — all 482 tests pass (10 new).
- `flutter build apk --debug` — builds successfully with the plugin.

### Limitations

- Recognition quality depends on the device recogniser and microphone; the
  preview/Quick Entry step is always available for corrections.
- Category/account matching is by name; unmatched names fall back to the first
  matching category kind and the first account.
- Amounts are parsed from spoken digits, not spelled-out words ("two fifty").

---

## Phase 4 backlog (ranked)

| Rank | Feature | Why it matters | Effort | Notes |
|------|---------|----------------|--------|-------|
| 1 | **SMS capture enhancements** | Close the gap to true auto-capture | Medium | **Shipped ✅** — on-open scan, durable drafts, background `RECEIVE_SMS` receiver, promotional filtering, advisory sender verification, and user-configurable allow/block list. |
| 2 | **Bank statement PDF import** | Monthly reconciliation | High | **Shipped ✅** — local text extraction + generic statement parser reusing the CSV write path. **Hardening ✅** — password-protected PDFs via `flutter_pdf_text` fallback, encryption detection, proper error messages, temp file cleanup. **Presets ✅** — built-in bank layouts (HDFC/ICICI/SBI/Axis/Kotak/RBL/Federal) and a save/edit/delete CSV column-mapping editor. |
| 3 | **Split bills / group expenses** | Roommates, trips, family | Medium | **Shipped ✅** — repo, screen, settle tracking, tests |
| 4 | **Recurring bill detection** | “Netflix 3 months running — make it recurring?” | Medium | **Shipped ✅** — pure-Dart pattern mining, suggest → Reminders |
| 5 | **Tax-saver dashboard (80C/80D/24b)** | Yearly planning | Medium | **Shipped ✅** — keyword rollups against statutory limits |
| 6 | **Home-screen widgets** | Glanceable without unlock | Medium | **Shipped ✅** — native `AppWidgetProvider`, Dart-pushed JSON, privacy mask, pin shortcut |
| 7 | **GST invoice scanner** | Business ITC claims | Very high | **Shipped ✅** — on-device ML Kit OCR + GSTIN/HSN/tax parser → Quick Entry. **Line-item hardening ✅** — tables, per-item HSN, taxable/exempt distinction, per-line tax rates. |
| 8 | **Voice entry / Gold tracker / SIP tracker / family sync** | Nice-to-haves | High | **Voice entry ✅ shipped** — on-device speech recognition + smart parsing → Quick Entry. Gold/SIP/family sync remain P2 per the audit. |

### Recommended next slices

1. **Gold tracker / SIP tracker / family sync** — remaining audit P2 items.
2. **Bank CSV kind inference** — derive Expense/Income from separate
   withdrawal/deposit columns so real bank exports need less manual mapping.

The GST scanner already paid the one-time cost of a native OCR dependency, so
further GST work is pure Dart on top of it.

---

## Design notes

- **No schema migration was required** for any Phase 4 feature so far —
  `NetWorthSnapshots`, `BillSplits` and `BillSplitMembers` shipped in v1; SMS
  state and the widget snapshot live in SharedPreferences/native prefs; PDF
  import reuses the CSV write path; GST invoices flow into the normal Quick
  Entry path; recurring detection and tax savings are pure-Dart rollups over
  existing rows.
- **Money stays in integer paise**; every feature reuses `Money` / `AmountText`.
- **Additive changes only** — existing screens are unchanged apart from new
  Settings tiles and the optional Quick Entry prefill path.
- **Feature isolation** — the SMS parser, recurring detector and tax classifier
  are plain Dart (no Flutter dependency), so each is unit-testable on its own
  and keeps its eligibility rules in one place.
- **Suggestions, never silent edits** — recurring detection, tax classification
  and SMS drafts only propose; nothing is inserted, tagged or rewritten unless
  the user acts.
- **Drafts stay local** — auto-scan candidates are cached as compact JSON in
  SharedPreferences (capped at 200, 15-minute cooldown) with the same masking
  rules as the rest of the app; no draft ever leaves the device.
- **Widget data is display-only** — the snapshot is three integers plus a month
  label and a privacy flag, written to app-private native prefs. It is masked
  in privacy mode, is never uploaded, and holds no merchant names or accounts.
