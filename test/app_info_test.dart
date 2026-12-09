import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/constants/app_info.dart';

void main() {
  test('appVersion matches the pubspec version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*(\d+\.\d+\.\d+)\+',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec.yaml has no semantic version');
    expect(match!.group(1), appVersion);
  });
}
