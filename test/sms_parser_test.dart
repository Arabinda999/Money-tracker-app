import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/sms_capture/sms_parser.dart';
import 'package:arabinda_money/features/sms_capture/sms_reader.dart';

SmsMessage _msg(
  String body, {
  String id = '1',
  String sender = 'AD-HDFCBK',
  DateTime? at,
}) {
  return SmsMessage(
    id: id,
    sender: sender,
    body: body,
    receivedAt: at ?? DateTime(2026, 11, 12, 10, 30),
  );
}

void main() {
  const parser = SmsTransactionParser();

  group('debit / expense parsing', () {
    test('HDFC UPI debit extracts amount and VPA', () {
      final c = parser.parse(_msg(
        'Rs.500.00 debited from A/c XX1234 on 12-11-26 to VPA '
        'swiggy@ybl (UPI Ref No 123456789). Avl Bal Rs.5000.00',
      ));
      expect(c, isNotNull);
      expect(c!.kind, TxKind.expense);
      expect(c.amountMinor, 50000);
      expect(c.merchant, 'swiggy@ybl');
      expect(c.isExpense, isTrue);
    });

    test('ICICI "Info:" narration is used as the merchant', () {
      final c = parser.parse(_msg(
        'Dear Customer, a/c XX123 debited by INR 2,499.00 on 12-Nov-26. '
        'Info: FLIPKART. Avl Bal INR 10,000.00',
        sender: 'AD-ICICIB',
      ));
      expect(c, isNotNull);
      expect(c!.kind, TxKind.expense);
      expect(c.amountMinor, 249900);
      expect(c.merchant, 'FLIPKART');
    });

    test('UPI "Sent ... to" extracts the handle', () {
      final c = parser.parse(_msg(
        'Sent Rs.200 to abc@okaxis on 12-11-26. UPI Ref 123456. '
        'Avl Bal Rs.1000.00',
        sender: 'AD-UPI',
      ));
      expect(c, isNotNull);
      expect(c!.amountMinor, 20000);
      expect(c.kind, TxKind.expense);
      expect(c.merchant, 'abc@okaxis');
    });

    test('card spend uses the "at <merchant>" clause', () {
      final c = parser.parse(_msg(
        'INR 1,234.50 spent on your HDFC Bank Credit Card ending 1234 at '
        'SWIGGY on 12 Nov 26. Avl limit INR 50,000.00',
        sender: 'AD-HDFCBK',
      ));
      expect(c, isNotNull);
      expect(c!.amountMinor, 123450);
      expect(c.kind, TxKind.expense);
      expect(c.merchant, 'SWIGGY');
    });

    test('"Payment of ... was successful" is an expense', () {
      final c = parser.parse(_msg(
        'Payment of Rs.499.00 to NETFLIX was successful. '
        'Avl Bal Rs.1,000.00',
      ));
      expect(c, isNotNull);
      expect(c!.amountMinor, 49900);
      expect(c.kind, TxKind.expense);
      expect(c.merchant, 'NETFLIX');
    });

    test('Indian grouping is parsed correctly', () {
      final c = parser.parse(_msg(
        'Rs.1,25,000.00 debited from A/c XX9999. Avl Bal Rs.5,000.00',
      ));
      expect(c, isNotNull);
      expect(c!.amountMinor, 12500000);
    });

    test('debit without a merchant still parses', () {
      final c = parser.parse(_msg(
        'Rs.100.00 debited for SMS charges. Avl Bal Rs.1000.00',
      ));
      expect(c, isNotNull);
      expect(c!.amountMinor, 10000);
      expect(c.merchant, isNull);
      expect(c.title, 'SMS payment');
    });
  });

  group('credit / income parsing', () {
    test('salary credit', () {
      final c = parser.parse(_msg(
        'Rs.5,000.00 credited to A/c XX1234 on 12-11-26. Info: SALARY. '
        'Avl Bal Rs.25,000.00',
      ));
      expect(c, isNotNull);
      expect(c!.kind, TxKind.income);
      expect(c.amountMinor, 500000);
      expect(c.merchant, 'SALARY');
    });

    test('refund credit', () {
      final c = parser.parse(_msg(
        'Refund of Rs.1,200.00 credited to your account on 12-11-26.',
      ));
      expect(c, isNotNull);
      expect(c!.kind, TxKind.income);
      expect(c.amountMinor, 120000);
    });
  });

  group('conservative rejection', () {
    test('OTP messages are ignored', () {
      final c = parser.parse(_msg(
        '123456 is your OTP for a transaction of Rs.500.00. '
        'Do not share it with anyone.',
      ));
      expect(c, isNull);
    });

    test('promotional cashback blasts are ignored', () {
      final c = parser.parse(_msg(
        'Get Rs.500 cashback on your next order. Apply now!',
        sender: 'AD-OFFER',
      ));
      expect(c, isNull);
    });

    test('failed payments are ignored', () {
      final c = parser.parse(_msg(
        'Rs.500.00 debited from A/c XX1234 on 12-11-26 failed. '
        'Avl Bal Rs.5000.00',
      ));
      expect(c, isNull);
    });

    test('bill reminders without a debit/credit verb are ignored', () {
      final c = parser.parse(_msg(
        'Your bill of Rs.500 is due on 20 Nov. Pay now to avoid late fees.',
      ));
      expect(c, isNull);
    });

    test('balance-only messages are ignored', () {
      final c = parser.parse(_msg('Avl Bal Rs.5,000.00 in A/c XX1234'));
      expect(c, isNull);
    });

    test('a message with no currency amount is ignored', () {
      final c = parser.parse(_msg('Rs debited from A/c XX1234'));
      expect(c, isNull);
    });
  });

  test('balance clause is never mistaken for the transaction amount', () {
    final c = parser.parse(_msg(
      'Rs.250.00 debited from A/c XX1234. Avl Bal Rs.9,750.00',
    ));
    expect(c, isNotNull);
    expect(c!.amountMinor, 25000);
  });

  group('sender verification', () {
    test('a known bank sender is verified', () {
      final c = parser.parse(_msg(
        'Rs.100.00 debited from A/c XX1',
        sender: 'AD-HDFCBK',
      ));
      expect(c, isNotNull);
      expect(c!.senderVerified, isTrue);
    });

    test('an unknown sender is still parsed but flagged', () {
      final c = parser.parse(_msg(
        'Rs.100.00 debited from A/c XX1',
        sender: 'AD-XYZ123',
      ));
      expect(c, isNotNull);
      expect(c!.senderVerified, isFalse);
    });

    test('senderVerified survives a JSON round-trip', () {
      final verified = parser.parse(_msg(
        'Rs.10.00 debited from A/c XX1',
        sender: 'AD-HDFCBK',
      ))!;
      final unverified = parser.parse(_msg(
        'Rs.10.00 debited from A/c XX1',
        sender: 'AD-XYZ123',
      ))!;

      expect(SmsCandidate.fromJson(verified.toJson())!.senderVerified, isTrue);
      expect(
        SmsCandidate.fromJson(unverified.toJson())!.senderVerified,
        isFalse,
      );
    });

    test('legacy cached rows without a verified flag default to verified', () {
      final c = parser.parse(_msg(
        'Rs.10.00 debited from A/c XX1',
        sender: 'AD-XYZ123',
      ))!;
      final legacy = Map<String, Object?>.from(c.toJson())..remove('verified');

      expect(SmsCandidate.fromJson(legacy)!.senderVerified, isTrue);
    });
  });

  group('promotional filtering', () {
    test('a debit message carrying marketing language is rejected', () {
      final c = parser.parse(_msg(
        'Rs.500.00 debited from A/c XX1234. To unsubscribe click here.',
        sender: 'AD-HDFCBK',
      ));
      expect(c, isNull);
    });

    test('a promotional sender is rejected even with a real debit verb', () {
      final c = parser.parse(_msg(
        'Rs.500.00 debited from A/c XX1234',
        sender: 'AD-OFFER',
      ));
      expect(c, isNull);
    });
  });

  group('extra transaction verbs', () {
    test('"deducted" is an expense', () {
      final c = parser.parse(_msg(
        'Rs.199.00 deducted for your subscription on 12-11-26.',
        sender: 'AD-HDFCBK',
      ));
      expect(c, isNotNull);
      expect(c!.kind, TxKind.expense);
      expect(c.amountMinor, 19900);
    });

    test('"charged" is an expense', () {
      final c = parser.parse(_msg(
        'Rs.250.00 charged to your card ending 1234.',
        sender: 'AD-HDFCBK',
      ));
      expect(c, isNotNull);
      expect(c!.kind, TxKind.expense);
      expect(c.amountMinor, 25000);
    });
  });

  test('candidate keeps message identity and timestamp', () {
    final at = DateTime(2026, 10, 1, 9, 15);
    final c = parser.parse(_msg(
      'Rs.10.00 debited from A/c XX1',
      id: 'sms-42',
      sender: 'VK-SBIINB',
      at: at,
    ));
    expect(c, isNotNull);
    expect(c!.messageId, 'sms-42');
    expect(c.sender, 'VK-SBIINB');
    expect(c.receivedAt, at);
  });
}
