# Reminder Reliability — Real-Device Testing Checklist

Use this in Phase 7 and re-run before every release. Goal: **reminders fire with no
internet, after reboot, on aggressive OEM phones.**

## Setup
- [ ] Test device: a **real phone** (emulators delay alarms). Prefer one with aggressive
      battery management (Xiaomi/Oppo/Vivo/Samsung/OnePlus) — that's the worst case.
- [ ] Android version noted (12+/13+ changes permissions).
- [ ] Fresh install of the release build (not debug).

## Permissions
- [ ] Notification permission dialog appears (Android 13+ `POST_NOTIFICATIONS`) and works when allowed/denied.
- [ ] **Exact alarm** permission: Android 12+ shows the SCHEDULE_EXACT_ALARM flow;
      Android 14+ special-access screen opens. App degrades to inexact with a visible warning chip.
- [ ] Battery-optimization guidance screen lists the device's OEM steps
      (Xiaomi: Autostart + No restrictions; Samsung: Remove from sleeping apps;
      Oppo/Vivo: allow auto-start + lock app in recents).
- [ ] After reboot, all reminders still scheduled (BOOT_COMPLETED receiver reschedules).

## Schedule & fire
- [ ] EMI reminder set for "today + 1 minute" fires at the right minute (exact alarm).
- [ ] Lead times: 7-day, 3-day, 1-day, same-day morning (9:00), overdue — each variant fires once.
- [ ] Repeating monthly reminder fires again next cycle without drift.
- [ ] "Repeat until marked paid" keeps firing daily after due date until user taps **Mark paid**.
- [ ] Snooze +5 min fires on time; snooze state survives app kill.
- [ ] Notification actions work: **Mark paid** (creates paid expense/updates record),
      **Snooze**, **Open** (deep-links to the right screen).
- [ ] Two reminders due the same minute → both visible (no overwrite).
- [ ] Sound + vibration respected; DND behavior is non-blocking default.
- [ ] Timezone change (IST → foreign zone) doesn't double-fire or skip.
- [ ] Daylight/battery saver mode: reminders still fire (WorkManager fallback path).

## After app update
- [ ] Install new APK over old → reminders rescheduled (version-change receiver).
- [ ] No duplicate notifications after update.

## Stress
- [ ] 50+ reminders scheduled: scheduling completes, no ANR.
- [ ] Airplane mode ON for 24h → reminders still fire (fully local).
- [ ] Kill app from recents + reboot → next reminder still fires.

> Log every failure with device model, Android version, and exact build — reliability
> bugs are usually OEM-specific.

## Phase 7 emulator verification — 19 Nov 2026

Done on the release APK (Pixel emulator, Android 16 / API 36, 720x1280):

- [x] Notification permission (`POST_NOTIFICATIONS`) requested and granted; banner clears.
- [x] Exact-alarm special access granted; newly added reminders arm with
      `window=0 exactAllowReason=permission`.
- [x] Create reminder → fires at the exact minute; notification shows **Mark paid**,
      **Snooze 1h**, **Open**, with the amount and due label.
- [x] Snooze → snackbar "Snoozed until …", a new exact alarm armed for +1 h.
- [x] Mark paid from the notification → row moves to **Done**, pending snooze alarm is
      cancelled (`alarm_cancelled` in `dumpsys alarm`).
- [x] Tapping the notification body opens the Reminders screen.
- [x] Privacy mode masks the notification amount to `₹••••`.
- [x] Demo toggle OFF removes demo reminders (real reminder survives); toggle ON reseeds
      all five; no foreign-key crash.
- [x] Cold reboot: `ScheduledNotificationBootReceiver` restores the pending alarms. The OS
      delivered `BOOT_COMPLETED` **~3 minutes after** `sys.boot_completed=1`, so allow
      several minutes before judging reboot behavior.

Still needs a **real phone** (emulators do not model OEM battery killers):

- [ ] 24 h airplane mode with 50+ reminders.
- [ ] Xiaomi/Oppo/Vivo/Samsung autostart + "no restrictions" instructions.
- [ ] Timezone change and DST-free IST sanity check.
- [ ] App update over an existing install (MY_PACKAGE_REPLACED reschedule).

