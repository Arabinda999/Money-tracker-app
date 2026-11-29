import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/formatting/money.dart';

void main() {
  group('Indian digit grouping', () {
    test('basic cases', () {
      expect(Money.group(0), '0');
      expect(Money.group(9), '9');
      expect(Money.group(123), '123');
      expect(Money.group(1234), '1,234');
      expect(Money.group(125000), '1,25,000');
      expect(Money.group(1000000), '10,00,000');
      expect(Money.group(123456789), '12,34,56,789');
    });

    test('negatives keep sign only once', () {
      expect(Money.group(-125000), '-1,25,000');
      expect(Money.group(-500), '-500');
    });
  });

  group('inr formatting', () {
    test('symbol + grouping', () {
      expect(Money.inr(12500000), '₹1,25,000');
      expect(Money.inr(12500050, decimals: true), '₹1,25,000.50');
      expect(Money.inr(12500050, withSymbol: false), '1,25,000');
      expect(Money.inr(0), '₹0');
      expect(Money.inr(-25000), '-₹250');
    });

    test('compact lakh/crore', () {
      expect(Money.compact(10000000), '₹1L'); // 1 lakh paise? no: 1e7 paise = 1L rupees
      expect(Money.compact(12500000), '₹1.25L');
      expect(Money.compact(150000000), '₹15L');
      expect(Money.compact(2500000000), '₹2.5Cr'); // 2.5 crore rupees
      expect(Money.compact(12500), '₹125');
      expect(Money.compact(0), '₹0');
      expect(Money.compact(-10000000), '-₹1L');
    });
  });

  group('parse', () {
    test('indian grouped input', () {
      expect(Money.parse('1,25,000'), 12500000);
      expect(Money.parse('₹ 1,25,000.50'), 12500050);
      expect(Money.parse('12.5'), 1250);
      expect(Money.parse('0.5'), 50);
      expect(Money.parse(''), 0);
      expect(Money.parse('abc'), 0);
      expect(Money.parse('-250'), -25000);
      expect(Money.parse('1 000'), 100000);
    });
  });

  test('round trip', () {
    const minor = 12345678;
    expect(Money.parse(Money.inr(minor, decimals: true)), minor);
  });

  test('double conversions', () {
    expect(Money.fromDouble(125.5), 12550);
    expect(Money.toDouble(12550), 125.5);
  });
}
