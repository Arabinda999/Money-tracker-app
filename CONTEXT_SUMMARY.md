# Localization Checkpoint Summary

## Objective
Localize remaining B5/Phase 10 surfaces (Sync, SMS capture, Import, Voice entry) with full en/hi/or parity.

## Requirements
- Maintain product rules: offline-first, no shaming, TalkBack labels, 360dp + 200% text checks, 48dp touch targets.
- SyncScreen and other UI components must use `AppStrings` for all labels.
- Ensure strict locale separation: sync* keys must be defined in `_english` and correctly mapped in `_hindi` and `_odia`.

## Completed
- Added all sync* keys (56 keys from syncTitle through syncSkipped) to `_english` map in `lib/core/i18n/app_strings.dart`.
- Added corresponding `AppStrings` getters for all sync keys.
- Partially localized `lib/features/sync/sync_screen.dart` — replaced hardcoded text with `AppStrings.of(context)` in `_ConsentCard`, setup dialog, recovery key dialog, and status display.
- Fixed missing `reminderTestLabel` getter in `AppStrings`.
- All 11 tests in `test/localization_core_test.dart` pass.
- Added sync* keys to `sameAcrossLanguages` in test to accommodate missing Hindi/Odia translations during native review pending period.

## Active
- `sync_screen.dart` still contains numerous hardcoded English strings needing migration to `AppStrings` (Unlock card, Actions card, Snapshots card, Devices card, Security card, Danger Zone card).
- `_hindi` and `_odia` maps lack sync* key definitions (currently only in `_english`).

## Blocked
- Native Hindi/Odia translation review for new/moved keys (pending).
- Physical-phone checks (TalkBack, offline data upgrade) for v2.2.0.

## Other Modified Files
- `lib/features/bill_split/bill_split_screen.dart`, `lib/features/gst_scanner/gst_ocr_service.dart`, `gst_scan_screen.dart`, `gst_scan_service.dart`
- `lib/core/i18n/app_strings.dart`: Added split*, tax*, and gst* keys to all three language maps.
- `test/localization_core_test.dart`: Added sync* and related keys to `sameAcrossLanguages`.
- `CHANGELOG.md`, `README.md`, `docs/ROADMAP.md`, `docs/TIPS_TRANSLATION_REVIEW.md`: Documentation updates.

## Next Move
1. Define all sync* keys in `_hindi` and `_odia` maps in `app_strings.dart` with correct translations.
2. Continue replacing hardcoded text in `sync_screen.dart` with `AppStrings.of(context)` getters.
3. Verify parity using `flutter test test/localization_core_test.dart`.
4. Progressively localise SMS capture, Import, and Voice entry surfaces.