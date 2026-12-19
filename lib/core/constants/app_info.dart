/// Human-readable app identity.
///
/// [appVersion], [appBuildNumber] and [releaseCertSha256] are kept in sync
/// with `pubspec.yaml` and `scripts/release-expectations.properties`. The
/// `app_info_test.dart` test fails if they drift apart, so they cannot go
/// stale silently.
const appDisplayName = 'Dhan Diary';
const appVersion = '2.0.0';
const appBuildNumber = 14;

/// SHA-256 of the release signing certificate (lowercase hex, no colons).
/// Shown as a prefix on Settings > About so two builds can be compared.
const releaseCertSha256 =
    '676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9';
