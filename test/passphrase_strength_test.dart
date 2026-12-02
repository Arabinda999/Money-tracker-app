import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/features/backup/backup_service.dart';
import 'package:arabinda_money/features/backup/passphrase_strength.dart';

void main() {
  test('shares the minimum length with the backup service', () {
    expect(kPassphraseMinLength, kBackupMinPassphrase);
  });

  test('flags short and empty passphrases', () {
    for (final value in ['', 'short', '1234567']) {
      final check = evaluatePassphrase(value);
      expect(check.strength, PassphraseStrength.tooShort, reason: value);
      expect(check.meetsMinimum, isFalse);
      expect(check.progress, 0);
      expect(check.label, 'Too short');
    }
  });

  test('a single lowercase word is weak', () {
    final check = evaluatePassphrase('password');
    expect(check.strength, PassphraseStrength.weak);
    expect(check.bits, lessThan(40));
    expect(check.hint, isNotEmpty);
  });

  test('mixing classes improves the estimate', () {
    final check = evaluatePassphrase('Password1');
    expect(check.strength, PassphraseStrength.fair);
    expect(check.bits, inInclusiveRange(40, 59));
  });

  test('a multi-word passphrase with digits and symbols is very strong', () {
    final check = evaluatePassphrase('open sesame 123');
    expect(check.strength, PassphraseStrength.veryStrong);
    expect(check.bits, greaterThanOrEqualTo(80));
    expect(check.progress, greaterThan(0.8));
  });

  test('repeating one character is discounted', () {
    final check = evaluatePassphrase('aaaaaaaaaaaa');
    expect(check.strength, PassphraseStrength.weak);
    expect(check.bits, lessThan(40));
  });

  test('progress stays within 0..1', () {
    for (final value in ['password', 'Password1', 'open sesame 123']) {
      final check = evaluatePassphrase(value);
      expect(check.progress, inInclusiveRange(0.0, 1.0), reason: value);
    }
  });
}
