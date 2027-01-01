#!/bin/bash
# scripts/check_l10n.sh
# Localization & money-formatting quality gate.
#
# 1. Parity: every key in the English table exists in Hindi and Odia (and
#    vice versa), with identical `{placeholders}` and ICU plural structure.
# 2. Raw money: no screen formats rupees by hand — everything goes through
#    Money.inr / Money.compact / AmountText so Indian grouping is consistent.
#
# Both checks are pure Dart and exit non-zero on failure, so CI fails hard.
set -euo pipefail

echo "Running Localization Quality Gate..."

dart run scripts/check_parity.dart
dart run scripts/check_raw_money.dart

echo "Localization Quality Gate Finished."
