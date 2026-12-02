import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/core/theme/app_theme.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/transaction_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/recurring_detection/recurring_detection_screen.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late TransactionRepository txRepo;
  late int accountId;
  late int categoryId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
    txRepo = TransactionRepository(db);
    accountId = await idOfAccount(db, 'HDFC');
    categoryId = await idOfCategory(db, 'Food');
  });

  tearDown(() => db.close());

  Future<void> addMonthlyNetflix() async {
    final now = DateTime.now();
    // Use the 1st of the month so all dates are safely in the past.
    final anchorMonth = now.month == 1 ? 12 : now.month - 1;
    final anchorYear = now.month == 1 ? now.year - 1 : now.year;
    for (var i = 0; i < 4; i++) {
      int m = anchorMonth - i;
      int y = anchorYear;
      while (m < 1) {
        m += 12;
        y -= 1;
      }
      final date = DateTime(y, m, 1);
      await txRepo.insert(
        TransactionsCompanion.insert(
          kind: TxKind.expense,
          amountMinor: 99900, // ₹999
          categoryId: Value(categoryId),
          accountId: accountId,
          dateKey: AppDateKeys.of(date),
          occurredAt: date.millisecondsSinceEpoch,
          merchant: const Value('Netflix'),
          currency: 'INR',
          createdAt: date.millisecondsSinceEpoch,
          updatedAt: date.millisecondsSinceEpoch,
        ),
      );
    }
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          home: const RecurringDetectionScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('shows empty state when no patterns detected', (tester) async {
    await pumpScreen(tester);

    expect(find.text('No recurring patterns found'), findsOneWidget);
    expect(find.text('Scan again'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('displays a detected monthly pattern with details', (
    tester,
  ) async {
    await addMonthlyNetflix();

    await pumpScreen(tester);

    expect(find.text('Netflix'), findsOneWidget);
    expect(find.textContaining('Monthly'), findsWidgets);
    expect(find.textContaining('4x'), findsWidgets);
    expect(find.text('Create reminder'), findsOneWidget);
    expect(find.text('Next predicted dates'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('refresh keeps the detected pattern visible', (tester) async {
    await addMonthlyNetflix();

    await pumpScreen(tester);
    expect(find.text('Netflix'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    expect(find.text('Netflix'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('privacy mode masks the recurring amount', (tester) async {
    SharedPreferences.setMockInitialValues({'privacy_mode': true});
    await addMonthlyNetflix();

    await pumpScreen(tester);

    expect(find.text('••••'), findsWidgets);
    expect(find.text('₹999'), findsNothing);

    await unmount(tester);
  });
}
