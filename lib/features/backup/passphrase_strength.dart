/// Offline passphrase strength estimate for the backup UI.
///
/// This is a rough entropy heuristic — length plus character-class diversity —
/// not a crack-time guarantee. Its job is to nudge the user away from a short
/// or single-class passphrase and to show that longer is better.
library;

import 'dart:math' as math;

/// Minimum accepted length, shared with [BackupService].
const int kPassphraseMinLength = 8;

enum PassphraseStrength { tooShort, weak, fair, strong, veryStrong }

class PassphraseCheck {
  final PassphraseStrength strength;

  /// Estimated entropy in bits (0 for [PassphraseStrength.tooShort]).
  final int bits;

  /// 0..1, for a progress meter.
  final double progress;

  final String label;
  final String hint;

  const PassphraseCheck({
    required this.strength,
    required this.bits,
    required this.progress,
    required this.label,
    required this.hint,
  });

  /// True once the passphrase meets the minimum length.
  bool get meetsMinimum => strength != PassphraseStrength.tooShort;
}

/// Evaluates [value]. Never throws; an empty value is "too short".
PassphraseCheck evaluatePassphrase(String value) {
  if (value.length < kPassphraseMinLength) {
    return PassphraseCheck(
      strength: PassphraseStrength.tooShort,
      bits: 0,
      progress: 0,
      label: 'Too short',
      hint:
          'Use at least $kPassphraseMinLength characters — a short phrase is '
          'easier to guess.',
    );
  }

  var pool = 0;
  if (RegExp(r'[a-z]').hasMatch(value)) pool += 26;
  if (RegExp(r'[A-Z]').hasMatch(value)) pool += 26;
  if (RegExp(r'[0-9]').hasMatch(value)) pool += 10;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(value)) pool += 33;
  if (pool == 0) pool = 1;

  var bits = (value.length * (math.log(pool) / math.ln2)).floor();

  // A passphrase that is the same character repeated is weaker than its
  // length suggests ("aaaaaaaaaaaa").
  if (value.split('').toSet().length == 1) {
    bits = bits ~/ 3;
  }

  final PassphraseStrength strength;
  if (bits < 40) {
    strength = PassphraseStrength.weak;
  } else if (bits < 60) {
    strength = PassphraseStrength.fair;
  } else if (bits < 80) {
    strength = PassphraseStrength.strong;
  } else {
    strength = PassphraseStrength.veryStrong;
  }

  return PassphraseCheck(
    strength: strength,
    bits: bits,
    progress: (bits / 100).clamp(0.0, 1.0),
    label: switch (strength) {
      PassphraseStrength.weak => 'Weak',
      PassphraseStrength.fair => 'Fair',
      PassphraseStrength.strong => 'Strong',
      PassphraseStrength.veryStrong => 'Very strong',
      PassphraseStrength.tooShort => 'Too short',
    },
    hint: switch (strength) {
      PassphraseStrength.weak =>
        'Add length or a second word — this would be quick to guess.',
      PassphraseStrength.fair =>
        'A few more words would make this much harder to guess.',
      PassphraseStrength.strong => 'Good — keep it somewhere safe.',
      PassphraseStrength.veryStrong =>
        'Excellent. Store it separately from the backup file.',
      PassphraseStrength.tooShort => '',
    },
  );
}
