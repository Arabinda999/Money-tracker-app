# Document import (on-device OCR)

> Status: v1.3.0. Photos and text PDFs are read **entirely on the phone**.
> Nothing is uploaded. Every field is reviewed before it is saved.

## What it does

Open **Add loan → Scan the sanction letter** or **Add asset → Scan a receipt or
statement**, or read the privacy explainer in **Settings › Document import**.

1. Take a photo, pick one or more gallery pages, or choose a PDF.
2. The phone reads the text (ML Kit for images, the PDF text layer for PDFs).
3. A rule-based extractor fills a draft: lender, loan type, masked account
   last-4, amounts, rate and rate type, tenure, EMI, dates, due day, charges,
   insurance, prepayment/penalty, repayment mode, borrower — or, for assets,
   the asset type, institution, invested/current value, rate, dates, units,
   grams and purity.
4. **Review & confirm** shows every value with a confidence marker and the
   source line it came from. Values can be edited or cleared.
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
- If the printed EMI differs from the recomputed EMI by more than ₹2, a warning
  is shown and the EMI confidence is lowered. Nothing is silently corrected.
- A rate outside 0.5–30% p.a. is dropped with an "implausible" warning.
- EMI is rounded to the rupee, matching `LoanMath`.

## OCR behaviour

- Images are downscaled to ≤2400 px and read with ML Kit Latin + Devanagari.
- Multi-page gallery/PDF input is joined page by page.
- Text PDFs reuse `PdfTextExtractor`; password-protected PDFs prompt for the
  password. A PDF with no text layer (pure scan) reports that honestly rather
  than pretending it read the page.
- Progress is shown with a cancel button; cancelling saves nothing.
- Low-light/blurred photos produce a friendly "try again with more light"
  message instead of an empty form.

## Known limits

- Odia script OCR is not available; the UI tells the user.
- Scanned (image-only) PDFs are not rasterised for OCR in this release.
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
  derivation, implausible rate, Odia refusal, empty input.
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
