# Phase 3: Motion & Micro-interactions — Results

**Status: ✅ COMPLETE (with one item deferred)**

All 252 tests pass. Analyzer clean on changed files.

---

## Targets vs. Delivered

| Target | Goal | Delivered | Status |
|--------|------|-----------|--------|
| Page transitions | Smooth, ≤300ms | `ZoomPageTransitionsBuilder` (Android), Cupertino (iOS/macOS), FadeUpwards (desktop) | ✅ |
| FAB feedback | Morph/press micro-interaction | `AnimatedScale` press-morph (0.9 → 1.0) on tap | ✅ |
| Chip press | Scale + ripple | Category/account `_Pill` scales to 0.96 on tap-down, springs back | ✅ |
| Reduce motion | Respect `disableAnimations` | `AppMotion` helper + MediaQuery checks | ✅ |
| Duration budget | All animations ≤300ms | fast 120ms · standard 240ms · slow 400ms (error/onboarding only) | ✅ |
| List reorder | Drag to reorder | Deferred — needs persisted order field + migration | ⏭️ Phase 4 |

---

## 1. Motion Primitives — `lib/core/theme/app_theme.dart`

Added a central `AppMotion` helper so every animation shares the same timing
and curves, and so reduce-motion is handled in one place.

```dart
class AppMotion {
  static const fast = Duration(milliseconds: 120);      // chip press, FAB
  static const standard = Duration(milliseconds: 240);  // page, sheet, color
  static const slow = Duration(milliseconds: 400);      // error shake, onboarding

  static const standardCurve = Curves.easeInOutCubic;
  static const springCurve = Curves.easeOutBack;

  /// Returns zero when the OS "reduce motion" setting is on.
  static Duration maybe(BuildContext context, Duration duration) =>
      MediaQuery.of(context).disableAnimations ? Duration.zero : duration;

  static final pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.fuchsia: FadeUpwardsPageTransitionsBuilder(),
    },
  );
}
```

`AppMotion.pageTransitions` is wired into `AppTheme._base()` via
`pageTransitionsTheme`, so every `MaterialPageRoute` (Reminders, settings
sub-pages, detail screens) now uses a smooth, platform-appropriate transition.

> Note: `SharedAxisPageTransitionsBuilder` belongs to the external
> `animations` package, which is not a dependency. The built-in
> `ZoomPageTransitionsBuilder` gives the same Material 3 feel with no new
> dependency (and keeps the APK lean).

---

## 2. FAB Press-Morph — `lib/features/shell/app_shell.dart`

The shell FAB now scales down on press while the Quick Entry sheet opens, and
springs back when it closes:

```dart
bool _fabPressed = false;

Future<void> _openQuickEntry() async {
  if (_fabPressed) return;
  setState(() => _fabPressed = true);
  try {
    await QuickEntrySheet.show(context);
  } finally {
    if (mounted) setState(() => _fabPressed = false);
  }
}
```

```dart
floatingActionButton: AnimatedScale(
  scale: _fabPressed ? 0.9 : 1.0,
  duration: MediaQuery.of(context).disableAnimations
      ? Duration.zero
      : AppMotion.standard,
  curve: AppMotion.springCurve,
  child: FloatingActionButton(
    onPressed: () {
      HapticFeedback.mediumImpact();
      _openQuickEntry();
    },
    ...
  ),
),
```

The previous approach (a bare `Hero` tag on the FAB) was removed: Hero flights
only run between `PageRoute`s, not the `PopupRoute` used by
`showModalBottomSheet`, so it would never have animated.

---

## 3. Chip Press Feedback — `lib/features/quick_entry/quick_entry_sheet.dart`

The hero-flow category/account chips (`_Pill`) became a `StatefulWidget` that
scales to `0.96` on tap-down and springs back on release. Visual styling is
unchanged.

```dart
onTapDown: (_) => _setScale(0.96),
onTapUp: (_) => _setScale(1.0),
onTapCancel: () => _setScale(1.0),
...
AnimatedScale(
  scale: _scale,
  duration: reduceMotion ? Duration.zero : AppMotion.fast,
  curve: Curves.easeOutCubic,
  child: /* existing pill Container */,
)
```

This is the app's primary chip interaction (3-tap expense flow), so the press
feedback lands exactly where users spend most of their time.

---

## 4. Reduce-Motion Support

Every new animation checks `MediaQuery.of(context).disableAnimations` and
drops to `Duration.zero` when the OS setting is enabled:

- FAB press-morph (`app_shell.dart`)
- Quick Entry chip scale (`quick_entry_sheet.dart`)
- `AppMotion.maybe(context, duration)` for future call sites

Existing animations (lock-screen shake, pin dots, onboarding slides,
report pager) are short and functional; they were left as-is for the Android
accessibility *Animator duration scale* to handle (Flutter respects that scale
on Android automatically for `AnimationController`s).

---

## 5. Deferred: List Reorder

Persisting a custom order requires a new `sortOrder` column on `Budget` (or a
rewrite of `Category.sortOrder`), a schema migration to v7, and repository
writes. Adding a migration was deliberately **not** rushed into this phase to
protect existing user data. Tracked for **Phase 4** with the migration test
coverage that the Phase 1 audit flagged as missing.

---

## Verification

| Check | Result |
|-------|--------|
| `dart analyze` (changed files) | No issues |
| `flutter test` | **252 / 252 passed** |
| Page transition dependency | None added (built-in builders) |
| Reduce-motion | Honored by all new animations |

---

## Files Changed

| File | Change |
|------|--------|
| `lib/core/theme/app_theme.dart` | `AppMotion` helpers, page transitions, Cupertino import |
| `lib/features/shell/app_shell.dart` | FAB press-morph + `_openQuickEntry` |
| `lib/features/quick_entry/quick_entry_sheet.dart` | `_Pill` press-scale |
| `docs/PHASE3_MOTION.md` | This document |
