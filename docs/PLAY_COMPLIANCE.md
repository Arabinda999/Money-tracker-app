# Play Store compliance — Dhan Diary

Verified against the merged manifests and source at build time. Update this file
whenever permissions or data behaviour change.

## SMS / Call Log permissions

The Play Store build (`play` flavor) **declares no SMS or call-log
permissions**. It is therefore not subject to the SMS/Call Log permissions
policy and does not need a declared core-function exemption.

| Permission | Play build | Sideload build |
| --- | --- | --- |
| `READ_SMS` | absent | declared (runtime, opt-in) |
| `RECEIVE_SMS` | absent | declared (runtime, opt-in) |
| `SEND_SMS` | absent | absent |
| `READ_CALL_LOG` / `WRITE_CALL_LOG` | absent | absent |
| `READ_PHONE_STATE` | absent | absent |

How the Play build imports transactions without SMS access:

1. **Manual entry** — the primary path, always available.
2. **Paste to parse** — user pastes one bank/UPI message into the import sheet.
3. **Android share intent** — user shares text from Messages/WhatsApp to Dhan
   Diary (`ACTION_SEND`, `text/plain`).
4. **CSV import** — existing import flow.
5. **Manual categorization** — merchant → category learning still works from
   confirmed entries.

All parsing is on-device. Nothing is saved until the user confirms in Quick
Entry.

### Verify the merged manifest

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
flutter build apk --release --flavor play
$env:AAPT = "$env:LOCALAPPDATA\Android\sdk\build-tools\36.0.0\aapt2.exe"
& $env:AAPT dump permissions build/app/outputs/flutter-apk/app-play-release.apk
```

Confirm `READ_SMS` / `RECEIVE_SMS` do not appear. Repeat for the AAB with
`apkanalyzer manifest permissions`.

The `play` manifest uses `tools:node="remove"` so a future library that
contributes an SMS permission cannot silently re-add it.

## Data safety form (answer from the code, not from hope)

| Question | Answer |
| --- | --- |
| Does the app collect or share data? | **No** data is sent to the developer. |
| Is data encrypted in transit? | No developer server exists; no data is transmitted to us. Backups are encrypted at rest (AES-256-GCM). |
| Can users request deletion? | Yes — in-app delete, clear storage, uninstall; cloud data deletion removes encrypted sync blobs. |
| Data types collected | None by the developer. Locally processed: financial info, messages (user-selected or sideload inbox), photos/documents (user-selected), app settings. |
| Data shared with third parties | None sold or shared by the developer. Optional user-chosen cloud folder is a user action; contents are ciphertext. |
| Advertising / tracking | None. No ads SDK, no analytics SDK, no advertising ID. |

Notes for the reviewer:

- **ML Kit OCR** runs on-device. No images are uploaded by Dhan Diary.
- **Speech recognition** is provided by Android/platform; the app does not store
  audio.
- **Folder sync** writes encrypted blobs to a folder the user selects. The
  developer has no access.
- Automatic Android cloud backup is disabled (`allowBackup="false"`).

## Permissions actually declared (Play build)

From `aapt2 dump permissions` on the Play APK:

- `INTERNET`, `ACCESS_NETWORK_STATE` — optional features only; core app works
  fully offline.
- `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `SCHEDULE_EXACT_ALARM`,
  `VIBRATE` — local reminders.
- `USE_BIOMETRIC`, `USE_FINGERPRINT` — optional app lock.
- `RECORD_AUDIO` — optional voice entry.
- `BLUETOOTH*` — contributed by the speech/voice component.

Justify each in the Play Console permissions declaration; none are SMS or
call-log permissions.

## Store listing requirements

- [x] Privacy policy URL is live and returns HTTP 200:
      <https://arabinda999.github.io/Money-tracker-app/privacy-policy.html>
- [ ] Data safety form matches this document.
- [ ] App access: no login required.
- [ ] Ads: declare "No ads".
- [ ] Content rating questionnaire completed.
- [ ] Target audience: 18+ (finance app).
- [ ] Financial features declaration: the app is a record-keeping tool, not a
      lender or payment app.
- [ ] Screenshots and 512×512 icon uploaded from `branding/`.
- [ ] 1024×500 feature graphic uploaded from `branding/`.

## Privacy policy must reflect

- No developer backend, no ads, no analytics.
- Encrypted local database (SQLCipher).
- Encrypted backup/sync (AES-256-GCM + Argon2id).
- SMS behaviour split by build.
- ML Kit on-device OCR and platform speech recognition.
- Deletion paths.
- Legal placeholders completed (developer name, address, support email).

See `site/privacy-policy.html`.
