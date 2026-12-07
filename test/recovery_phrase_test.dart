import 'package:flutter_test/flutter_test.dart';
import 'package:arabinda_money/features/sync/recovery_phrase.dart';

void main() {
  test('generates valid 24-word recovery phrase', () {
    final phrase = generateRecoveryPhrase();
    final words = phrase.split(' ');
    expect(words, hasLength(24));
    expect(looksLikeRecoveryPhrase(phrase), isTrue);
  });

  test('normalizes spaces and casing', () {
    final phrase = generateRecoveryPhrase();
    final upperSpaced = '  ${phrase.toUpperCase()}  ';
    expect(normaliseRecoveryPhrase(upperSpaced), equals(phrase));
    expect(looksLikeRecoveryPhrase(upperSpaced), isTrue);
  });

  test('rejects invalid word count or invalid words', () {
    expect(looksLikeRecoveryPhrase('one two three'), isFalse);
    expect(
      looksLikeRecoveryPhrase(
        'invalid word list test test test test test test test test test test test test test test test test test test test test test test',
      ),
      isFalse,
    );
  });
}
