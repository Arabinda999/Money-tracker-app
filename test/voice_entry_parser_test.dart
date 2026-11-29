import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/voice_entry/voice_entry_service.dart';

void main() {
  final service = VoiceEntryService();

  group('expense parsing', () {
    test('spent N on category via account', () {
      final parsed = service.parseTransaction('spent 250 on groceries via UPI');
      expect(parsed, isNotNull);
      expect(parsed!.kind, TxKind.expense);
      expect(parsed.amountMinor, 25000);
      expect(parsed.category, 'Groceries');
      expect(parsed.account, 'Upi');
      expect(parsed.note, 'spent 250 on groceries via UPI');
    });

    test('paid N category via account', () {
      final parsed = service.parseTransaction('paid 1200 rent via HDFC');
      expect(parsed, isNotNull);
      expect(parsed!.kind, TxKind.expense);
      expect(parsed.amountMinor, 120000);
      expect(parsed.category, 'Rent');
      expect(parsed.account, 'Hdfc');
    });

    test('rupee symbol and decimals', () {
      final parsed = service.parseTransaction('spent ₹1,250.50 at Cafe');
      expect(parsed, isNotNull);
      expect(parsed!.kind, TxKind.expense);
      expect(parsed.amountMinor, 125050);
      expect(parsed.category, 'Cafe');
    });

    test('bare amount defaults to expense', () {
      final parsed = service.parseTransaction('250');
      expect(parsed, isNotNull);
      expect(parsed!.kind, TxKind.expense);
      expect(parsed.amountMinor, 25000);
    });
  });

  group('income parsing', () {
    test('received N salary', () {
      final parsed = service.parseTransaction('received 5000 salary');
      expect(parsed, isNotNull);
      expect(parsed!.kind, TxKind.income);
      expect(parsed.amountMinor, 500000);
      expect(parsed.category, 'Salary');
    });

    test('credited N income', () {
      final parsed = service.parseTransaction('credited 15000 income');
      expect(parsed, isNotNull);
      expect(parsed!.kind, TxKind.income);
      expect(parsed.amountMinor, 1500000);
    });
  });

  group('transfer parsing', () {
    test('transfer N to account', () {
      final parsed = service.parseTransaction('transfer 2000 to savings');
      expect(parsed, isNotNull);
      expect(parsed!.kind, TxKind.transfer);
      expect(parsed.amountMinor, 200000);
      expect(parsed.account, 'Savings');
    });
  });

  group('invalid input', () {
    test('empty text returns null', () {
      expect(service.parseTransaction('   '), isNull);
    });

    test('text without an amount returns null', () {
      expect(service.parseTransaction('bought some groceries'), isNull);
    });

    test('zero amount returns null', () {
      expect(service.parseTransaction('spent 0 on food'), isNull);
    });
  });
}