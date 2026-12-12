# Document import (on-device OCR)

> Status: v1.5.0. Photos and PDFs are read **entirely on the phone**.
> Nothing is uploaded. Every field is reviewed before it is saved.

## What it does

Open **Add loan → Scan the sanction letter** or **Add asset → Scan a receipt or
statement**, or read the privacy explainer in **Settings › Document import**.

1. Take photos, pick several gallery pages, or choose one or more PDFs. A
   staging tray shows every page before OCR starts.
2. Each page is checked for blur and exposure, then read on-device. Text-layer
   PDFs are read directly (subset fonts are decoded through their ToUnicode
   map); scanned PDFs are rasterised at 300 DPI and OCR'd.
3. A rule-based extractor fills a draft: lender, loan type, masked account
   last-4, amounts, rate and rate type, tenure, EMI, dates, due day, charges,
   insurance, prepayment/penalty, repayment mode, borrower — or, for assets,
   the asset type, institution, invested/current value, rate, dates, units,
   grams and purity.
4. **Review & confirm** groups values by confidence, shows the source line for
   each one, and offers alternative candidates (for example the printed first
   installment versus the schedule's regular EMI). Values can be edited or
   cleared; corrections are remembered on-device for the next scan.
5. Only after **Use these details** does the normal loan/asset editor receive
   the draft. The user still taps **Save**. Nothing is created automatically.

## Supported documents

Loans: personal, home, car, gold, education, business, loan-against-property
sanction letters and statements.

Assets:

| Document | Result |
|---|---|
| Gold / jewellery bill | gold holding, grams, purity, making charges, total |
| Sovereign Gold Bond | units, issue price, coupon rate, issue date |
| FD / RD receipt | principal, maturity value, rate, tenure, dates |
| PPF / EPF / NPS / SSY / KVP / NSC statement | deposit, rate, tenure |
| Mutual fund / stock note | invested value, units, current value |
| Insurance policy | premium, sum assured (used as policy value), maturity |
| Credit-card statement | recognised and summarised as **reference only** |

## Privacy rules (non-negotiable)

- OCR and extraction run on-device. Images are never uploaded.
- Before any text is stored or shown in the review sheet, PAN, Aadhaar, card
  numbers (Luhn-valid or next to a card keyword), CVV/CVC, and full account
  numbers are masked. Only a last-4 hint survives.
- The optional AI assist is **off by default** and is only compiled in when
  `--dart-define=DOC_AI_ENDPOINT=https://…` is supplied. When the user consents,
  only the already-masked text is sent; the image, PAN, Aadhaar, card numbers
  and CVV never leave the device. If the helper fails, the local result is kept.
- Encrypted document copies are opt-in (`Keep an encrypted copy`). The copy is
  sealed as `AMB1 | nonce | ciphertext | GCM tag` (AES-256-GCM) with a key kept
  in Android Keystore via `flutter_secure_storage`. Copies are not part of the
  `.ambackup` file.
- No analytics, no ads, no third-party SDK sees the document.

## Parsing and validation

- Indian formats: `₹1,23,456.78`, `Rs 5,00,000/-`, `5 lakh`, `1.2 crore`,
  `75k`; day-first dates (`15/04/2026`, `01.04.26`) and `01 Apr 2026`;
  `% p.a.`; tenure in months or years; due day (`5th of every month`).
- Devanagari and Odia digits are normalised to ASCII. Odia **script** is
  detected and flagged as unsupported (ML Kit has no Odia model here) — the app
  says so rather than guessing.
- If the rate is missing but principal, EMI and tenure are present, the rate is
  derived with the existing RATE solver and marked **derived**.
- If the printed EMI differs from the recomputed EMI by more than ₹5, a warning
  is shown and the EMI confidence is lowered. Nothing is silently corrected.
- A rate outside 0–60% p.a. is dropped with an "implausible" warning.
- When a repayment schedule repeats an installment that differs from the first
  period, the regular installment is used and the printed first amount stays
  available as a candidate.
- A value is only accepted when it matches its type: money must look like an
  amount, dates must parse as dates, tenures must be 1–600 months, and a
  borrower must look like a person's name. Application forms are flagged and
  their "requested" amount is saved at low confidence.
- EMI is rounded to the rupee, matching `LoanMath`.

## OCR behaviour

- Images are downscaled to ≤2400 px and read with ML Kit Latin + Devanagari.
- Multi-page gallery/PDF input is joined page by page; each page keeps its own
  line geometry so columns and key/value tables survive.
- Text PDFs reuse `PdfTextExtractor`, including subset fonts that store glyph
  IDs and need their ToUnicode CMap. Password-protected PDFs prompt for the
  password. When no usable text layer exists, pages are rasterised at 300 DPI
  and read by ML Kit rather than reported as unreadable.
- Pasted text and text-layer pages without geometry are stacked in reading
  order so label/value search still works.
- Progress is shown with a cancel button; cancelling saves nothing.
- Low-light/blurred photos produce a friendly "try again with more light"
  message instead of an empty form.

## Known limits

- Odia script OCR is not available; the UI tells the user.
- Application forms, profile sheets and loan-track sheets state what was
  requested, not what was sanctioned. They are recognised, the amount is
  flagged low-confidence, and the review screen asks for the missing terms
  instead of inventing them.
- The optional AI helper is a build-time endpoint; the default transport is
  disabled, so the feature is inert without a configured backend.
- Encrypted copies are device-bound (Keystore) and are intentionally excluded
  from backup files.
- Extraction is heuristic. Indian lender layouts vary; the review screen is the
  safety net and is always shown.

## Tests

- `test/doc_text_test.dart` — digit normalisation, Indian money/date/tenure
  parsing, redaction (PAN, Aadhaar, CVV, full account, Luhn card, invoice
  numbers left intact), Odia detection.
- `test/doc_extractor_test.dart` — synthetic HDFC/SBI/Bajaj sanction letters,
  gold bill, SGB, FD, PPF, LIC policy, card statement, EMI mismatch, rate
  derivation, implausible rate, Odia refusal, empty input, text-only pages,
  application forms and repayment schedules.
- `test/doc_synthetic_accuracy_test.dart` — 14-document corpus, 116 fields,
  field-level accuracy gate of 85% (currently 100%).
- `test/pdf_text_extractor_test.dart` — Flate/uncompressed content streams,
  subset-font ToUnicode decoding, blank pages, non-PDF input.
- `test/attachment_cipher_test.dart` — AES-256-GCM round-trip, tamper/tag
  detection, wrong key, malformed/truncated blobs, key length.
- `test/migration_test.dart` — v13 → v14 additive attachment columns retain
  existing receipt rows.

## Phone checklist

1. Add loan → Scan → take a photo of a printed sanction letter in good light.
2. Confirm the review sheet shows lender/amount/rate/tenure; check that the
   account is shown as `••••1234` and the PAN is masked.
3. Edit one value, confirm the editor receives the edit, then Save.
4. Repeat with the gallery (2 pages) and with a text PDF.
5. Try a password-protected PDF → enter password → fields appear.
6. Try a blank/dark photo → friendly retry message, no crash.
7. Toggle **Keep an encrypted copy**, save, reopen the app, confirm no plain
   image is written to shared storage.
8. Scan a gold bill and an FD receipt; check grams/purity and maturity value.
9. Set font scale 200% and width 360 dp: review fields and buttons remain
   readable and reachable, TalkBack announces each field and confidence.
10. Turn on airplane mode and repeat step 1 — behaviour is identical.
