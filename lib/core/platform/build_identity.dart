import 'package:flutter/services.dart';

// Prefixed because newer Flutter versions also export an `appBuildNumber`
// from services.dart, which would make an unprefixed import ambiguous.
import '../constants/app_info.dart' as info;

/// Identity of the installed build, read from Android's PackageManager so
/// Settings > About can show exactly what is on the phone (not a hard-coded
/// guess). Copying this text makes install/update problems diagnosable.
class BuildIdentity {
  const BuildIdentity({
    required this.appName,
    required this.flavor,
    required this.version,
    required this.buildNumber,
    required this.packageName,
    required this.certSha256,
  });

  final String appName;

  /// `sideload`, `play`, or `unknown` when the native channel is absent.
  final String flavor;
  final String version;
  final int buildNumber;
  final String packageName;

  /// Lowercase hex SHA-256 of the signing certificate (empty if unavailable).
  final String certSha256;

  static const channel = MethodChannel('com.dhandiary.app/app_info');

  /// Reads the identity from Android. Falls back to compile-time constants on
  /// platforms/tests where the channel is not registered.
  static Future<BuildIdentity> load() async {
    try {
      final map = await channel.invokeMethod<Map>('getBuildIdentity');
      if (map != null) {
        return BuildIdentity(
          appName: info.appDisplayName,
          flavor: (map['flavor'] as String?) ?? 'unknown',
          version: (map['versionName'] as String?) ?? info.appVersion,
          buildNumber: int.tryParse('${map['versionCode'] ?? ''}') ??
              info.appBuildNumber,
          packageName:
              (map['packageName'] as String?) ?? 'com.dhandiary.app',
          certSha256:
              ((map['certSha256'] as String?) ?? '').toLowerCase(),
        );
      }
    } on MissingPluginException {
      // Non-Android / widget tests.
    } on PlatformException {
      // Fall through to the compile-time identity.
    }
    return const BuildIdentity(
      appName: info.appDisplayName,
      flavor: 'unknown',
      version: info.appVersion,
      buildNumber: info.appBuildNumber,
      packageName: 'com.dhandiary.app',
      certSha256: info.releaseCertSha256,
    );
  }

  /// First 16 hex characters (64 bits) of the signing certificate SHA-256:
  /// enough to tell two keys apart at a glance.
  String get certPrefix =>
      certSha256.length >= 16 ? certSha256.substring(0, 16) : certSha256;

  String get flavorLabel => switch (flavor) {
        'sideload' => 'Sideload',
        'play' => 'Play',
        _ => 'Unknown',
      };

  String get versionLine => '$version (build $buildNumber)';

  String get certLine => certPrefix.isEmpty ? 'unavailable' : '$certPrefix…';

  /// Plain-text summary copied by the About screen's Copy button.
  String get copyText => [
        'App: $appName',
        'Flavor: $flavorLabel',
        'Version: $version',
        'Build: $buildNumber',
        'Package: $packageName',
        'Signing cert SHA-256: '
            '${certSha256.isEmpty ? 'unavailable' : certSha256}',
      ].join('\n');
}
