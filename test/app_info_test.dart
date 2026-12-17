import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/constants/app_info.dart';
import 'package:dhan_diary/core/platform/build_identity.dart';

void main() {
  test('appVersion and appBuildNumber match the pubspec version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec.yaml has no semantic version');
    expect(match!.group(1), appVersion);
    expect(int.parse(match.group(2)!), appBuildNumber);
  });

  test('releaseCertSha256 matches scripts/release-expectations.properties', () {
    final file = File('scripts/release-expectations.properties');
    expect(file.existsSync(), isTrue);
    final match = RegExp(
      r'^EXPECTED_CERT_SHA256=([0-9a-f]{64})\s*$',
      multiLine: true,
    ).firstMatch(file.readAsStringSync());
    expect(match, isNotNull);
    expect(match!.group(1), releaseCertSha256);
  });

  test('BuildIdentity formats a copyable summary', () {
    const id = BuildIdentity(
      appName: 'Dhan Diary',
      flavor: 'sideload',
      version: '1.5.2',
      buildNumber: 13,
      packageName: 'com.dhandiary.app.sideload',
      certSha256:
          '676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9',
    );
    expect(id.flavorLabel, 'Sideload');
    expect(id.versionLine, '1.5.2 (build 13)');
    expect(id.certPrefix, '676234b01d676ffc');
    expect(id.certLine, '676234b01d676ffc…');
    expect(id.copyText, contains('Flavor: Sideload'));
    expect(id.copyText, contains('Build: 13'));
    expect(id.copyText, contains('Package: com.dhandiary.app.sideload'));
    expect(id.copyText, contains('Signing cert SHA-256: 676234b0'));

    const play = BuildIdentity(
      appName: 'Dhan Diary',
      flavor: 'play',
      version: '1.5.2',
      buildNumber: 13,
      packageName: 'com.dhandiary.app',
      certSha256: '',
    );
    expect(play.flavorLabel, 'Play');
    expect(play.certLine, 'unavailable');
    expect(play.copyText, contains('Signing cert SHA-256: unavailable'));
  });
}
