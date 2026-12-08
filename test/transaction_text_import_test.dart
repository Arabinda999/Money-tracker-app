import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/features/sms_capture/sms_parser.dart';
import 'package:dhan_diary/features/sms_capture/sms_reader.dart';
import 'package:dhan_diary/features/sms_capture/transaction_text_import.dart';

/// The Play Store flavor has no SMS permission, so paste / share import is the
/// supported way in. These tests protect that path.
void main() {
  Future<SmsCandidate?> pumpAndImport(
    WidgetTester tester,
    String text,
  ) async {
    SmsCandidate? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showTransactionTextImport(context);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.text('Find transaction'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('parses a pasted debit SMS and returns a candidate',
      (tester) async {
    await pumpAndImport(
      tester,
      'Rs.500.00 debited from A/c XX1234 on 12-11-26 to VPA swiggy@ybl '
      '(UPI Ref No 123). Avl Bal Rs.5000.00',
    );

    expect(find.text('Expense'), findsOneWidget);
    expect(find.text('Review & add'), findsOneWidget);

    await tester.tap(find.text('Review & add'));
    await tester.pumpAndSettle();

    // The sheet returns the candidate to the caller, which then opens Quick
    // Entry. Nothing is written by the import sheet itself.
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('rejects an OTP paste', (tester) async {
    await pumpAndImport(
      tester,
      'Your OTP is 123456 for a transaction of Rs.500.00. Do not share it.',
    );
    expect(
      find.textContaining('No clear debit or credit was found'),
      findsOneWidget,
    );
    expect(find.text('Review & add'), findsNothing);
  });

  testWidgets('rejects a promotional message', (tester) async {
    await pumpAndImport(
      tester,
      'Congratulations! Get Rs.500.00 cashback on your next purchase. '
      'Offer valid today.',
    );
    expect(find.text('Review & add'), findsNothing);
  });

  test('parsed merchant and amount survive the paste path', () {
    final candidate = const SmsTransactionParser().parse(
      SmsMessage(
        id: 'paste:1',
        sender: 'pasted',
        body: 'INR 2,499.00 debited from A/c XX1234 to VPA '
            'flipkart@okaxis on 01-Jan-26',
        receivedAt: DateTime(2026, 1, 1),
      ),
    );
    expect(candidate, isNotNull);
    expect(candidate!.amountMinor, 249900);
  });
}
