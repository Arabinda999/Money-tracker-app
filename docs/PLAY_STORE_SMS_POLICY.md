# Play Store SMS Policy — Arabinda Money

**Status:** decision + declaration text for Sprint 2, item 4.
**Owner:** app maintainer.
**Last reviewed:** 2026-12-02.

Google treats `READ_SMS` and `RECEIVE_SMS` as **restricted permissions**. An app
that requests them must either (a) qualify for a declared core use case and be
approved, or (b) ship without them. This document records both paths so the
release decision is explicit and auditable.

---

## 1. What the app actually does with SMS

| Permission | When requested | Why | Data handling |
|---|---|---|---|
| `READ_SMS` | Runtime, only when the user opens **Settings → SMS capture** | Read bank/UPI payment texts from the inbox so they can become **draft** transactions | Parsed on-device by pure Dart; raw body shown only in the review queue |
| `RECEIVE_SMS` | Runtime, only when the user explicitly enables **Background SMS capture** | A `BroadcastReceiver` queues incoming bank/UPI texts while the app is closed | Stored in a local pending queue on the phone; user still reviews every draft |

Hard guarantees (enforced in code):

- **No sending, no modifying** messages (`sms_reader.dart` is read-only).
- **No upload** — there is no network call in the SMS path. The app is offline-first.
- **No automatic ledger writes** — a draft is inserted only after the user taps
  **Add** in the review queue (`sms_capture_screen.dart`).
- Access is **optional**; every other entry path (manual, voice, CSV/PDF import)
  works without it.
- Users can revoke access at any time in Android settings; the app degrades to
  the permission screen instead of crashing.

The SMS feature is therefore a **convenience for on-device transaction capture**,
not an SMS/MMS client, backup, or messaging tool.

---

## 2. Option A — Publish with SMS permissions (Play declaration)

If the app is submitted to Google Play with `READ_SMS` / `RECEIVE_SMS`, complete
the **Permissions Declaration Form → SMS or Call Log** section. Use the text
below (trim to the form's field limits).

### 2.1 Core functionality declaration

> Arabinda Money is an offline personal-finance ledger. The SMS permission is
> used solely to let the user turn bank and UPI payment messages into **draft**
> expense/income entries. Messages are parsed entirely on-device, are never
> sent or modified, and are never uploaded. No transaction is recorded until the
> user explicitly confirms it in the app's review queue. SMS access is optional;
> the app remains fully usable with manual entry, voice entry, and CSV/PDF
> import. The feature is not an SMS client and does not provide messaging,
> backup, or spam filtering.

### 2.2 Justification per permission

- **`READ_SMS`** — reads existing bank/UPI payment messages on explicit user
  action to suggest draft transactions.
- **`RECEIVE_SMS`** — opt-in background capture of the same payment messages so
  drafts are ready when the user next opens the app.

### 2.3 Data safety answers (Play Console)

- **Is data collected or shared?** No. SMS content is processed on-device and
  never leaves the phone.
- **Is data encrypted in transit?** N/A — no transmission.
- **Can users request deletion?** Yes — "Delete all my data" wipes the local
  database and queues instantly.
- **Data types:** Messages (processed on-device, not collected).

### 2.4 Review risks

- Google may reject a finance app that is not an SMS/MMS client. Have Option B
  ready before submitting.
- If rejected, do **not** re-submit the same build; ship the Play-safe variant
  below instead.

---

## 3. Option B — Play-safe build without SMS permissions

The Dart side already handles the absence of the feature: `SmsReader.isSupported`
returns `false` off-Android, and the screen shows *"SMS capture is not available
in this build."* on `permission_denied` / `unsupported`.

To ship a Play build that never requests the restricted permissions, add a
`play` product flavor with a manifest overlay that removes them and the
receiver.

### 3.1 Flavor overlay

Create `android/app/src/play/AndroidManifest.xml`:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools">
    <!-- Play build: no restricted SMS permissions. -->
    <uses-permission android:name="android.permission.READ_SMS"
        tools:node="remove" />
    <uses-permission android:name="android.permission.RECEIVE_SMS"
        tools:node="remove" />
    <application>
        <receiver android:name=".SmsReceiver" tools:node="remove" />
    </application>
</manifest>
```

### 3.2 Gradle flavors

In `android/app/build.gradle.kts`, inside `android { ... }`:

```kotlin
flavorDimensions += "distribution"
productFlavors {
    create("full") { dimension = "distribution" } // direct / F-Droid: SMS on
    create("play") { dimension = "distribution" } // Play: SMS off
}
```

> **Important:** the release-signing fail-closed guard matches exact task names
> (`assembleRelease`, `bundleRelease`, …). Flavored tasks are
> `assembleFullRelease`, `bundlePlayRelease`, etc. Update the guard to also
> match tasks whose name ends in `Release` **and** starts with
> `assemble`/`bundle`/`package` before relying on flavored releases.

### 3.3 Build commands

```bash
# Play (no SMS permissions)
flutter build appbundle --flavor play --release

# Direct / F-Droid (SMS enabled)
flutter build apk --flavor full --release
```

### 3.4 What Play users lose

Only automatic SMS capture. They keep manual entry, voice entry, CSV import,
PDF bank-statement import, and encrypted backup/restore.

---

## 4. Release checklist

- [ ] Decide Option A or B before the next store submission.
- [ ] If A: attach the declaration text and the data-safety answers above.
- [ ] If B: verify the merged manifest has **no** `READ_SMS`/`RECEIVE_SMS`:
      `./gradlew :app:processPlayReleaseManifest` then inspect
      `app/build/intermediates/merged_manifest/playRelease/AndroidManifest.xml`.
- [ ] Confirm the Play build shows the graceful "not available in this build"
      message instead of crashing.
- [ ] Re-run `flutter test` (SMS screen tests use a fake reader, so they stay
      green in both variants).
- [ ] Keep this document updated if the SMS feature changes.
