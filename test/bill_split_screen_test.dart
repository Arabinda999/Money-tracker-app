import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/bill_split_repository.dart';
import 'package:arabinda_money/features/bill_split/bill_split_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  group('BillSplitScreen', () {
    testWidgets('renders empty state when no splits', (WidgetTester widgetTester) async {
      final db = AppDatabase(NativeDatabase.memory());
      await widgetTester.pumpWidget(
        ProviderScope(
          overrides: [
            dbProvider.overrideWithValue(db),
          ],
          child: const MaterialApp(
            home: BillSplitScreen(),
          ),
        ),
      );

      // Wait for the stream to emit
      await widgetTester.pumpAndSettle();

      expect(find.text('No bill splits yet'), findsOneWidget);
      expect(find.textContaining('Split a restaurant bill'), findsOneWidget);
      expect(find.text('Create first split'), findsOneWidget);

      await db.close();
    });
  });

  group('BillSplitRepository', () {
    test('creates a split via repository', () async {
      // Test repository directly
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final db = AppDatabase(NativeDatabase.memory());
      final repo = BillSplitRepository(db);

      final now = DateTime.now();
      final dateKey = AppDate.dateKey(now);

      final splitId = await repo.create(
        title: 'Dinner',
        dateKey: dateKey,
        totalMinor: 15000,
        payerAccountId: null,
        note: 'Pizza night',
        members: const [],
      );

      expect(splitId, greaterThan(0));

      final all = await repo.getAll();
      expect(all.length, equals(1));
      expect(all[0].title, equals('Dinner'));

      await db.close();
    });
  });
}