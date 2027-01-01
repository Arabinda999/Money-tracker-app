import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/providers.dart';
import 'package:dhan_diary/data/repositories/repositories.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/settings/manage_entities_screen.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Manage categories & accounts: create/edit custom entities, archive and
/// restore them with Undo, and keep archived rows visible with a badge.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
  });

  tearDown(() => db.close());

  Future<void> pumpScreen(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: ManageEntitiesScreen()),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> clearSnackbars(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Finder rowAction(String rowTitle, IconData icon) => find.descendant(
    of: find.ancestor(of: find.text(rowTitle), matching: find.byType(ListTile)),
    matching: find.byIcon(icon),
  );

  Future<void> openNewCategory(WidgetTester tester) async {
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('New category'), findsOneWidget);
  }

  Future<void> tapSave(WidgetTester tester) async {
    final save = find.byKey(const Key('entity-save-button'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle(const Duration(milliseconds: 150));
    await tester.tap(save);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
  }

  testWidgets('creates, edits, archives and restores a custom category', (
    tester,
  ) async {
    await pumpScreen(tester);

    // Seeded categories are listed with their kind as subtitle.
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Salary'), findsOneWidget);

    // Empty name is rejected inline.
    await openNewCategory(tester);
    await tapSave(tester);
    expect(find.text('Give it a name'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('entity-name-field')), 'Pets');
    await tester.tap(find.byKey(const Key('category-kind-income')));
    await tester.pumpAndSettle(const Duration(milliseconds: 150));
    await tapSave(tester);

    expect(find.text('Category added'), findsOneWidget);
    expect(find.text('Pets'), findsOneWidget);
    final catRepo = CategoryRepository(db);
    final created = (await catRepo.allIncludingArchived()).firstWhere(
      (c) => c.name == 'Pets',
    );
    expect(created.kind, CategoryKind.income);

    // Edit the custom category name.
    await tester.tap(rowAction('Pets', Icons.edit_outlined));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Edit category'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('entity-name-field')),
      'Pets & Vet',
    );
    await tapSave(tester);
    expect(find.text('Category updated'), findsOneWidget);
    expect(find.text('Pets & Vet'), findsOneWidget);

    // Archive keeps the row (with badge) and can be undone.
    await tester.tap(rowAction('Pets & Vet', Icons.archive_outlined));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Category archived'), findsOneWidget);
    expect(find.text('Pets & Vet'), findsOneWidget);
    expect(find.textContaining('Archived'), findsWidgets);
    var row = (await catRepo.allIncludingArchived()).firstWhere(
      (c) => c.name == 'Pets & Vet',
    );
    expect(row.isArchived, isTrue);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    row = (await catRepo.allIncludingArchived()).firstWhere(
      (c) => c.name == 'Pets & Vet',
    );
    expect(row.isArchived, isFalse);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('creates, edits and archives an account on the Accounts tab', (
    tester,
  ) async {
    await pumpScreen(tester);

    await tester.tap(find.text('Accounts'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    // 'Cash' appears as both the account name and its type subtitle.
    expect(find.text('Cash'), findsWidgets);
    expect(find.text('HDFC'), findsOneWidget);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('New account'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('entity-name-field')),
      'Paytm Wallet',
    );
    // Pick the Wallet type from the account type dropdown.
    await tester.tap(find.byKey(const Key('account-type-bank')).last);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('account-type-wallet')).last);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tapSave(tester);

    expect(find.text('Account added'), findsOneWidget);
    expect(find.text('Paytm Wallet'), findsOneWidget);
    final acctRepo = AccountRepository(db);
    final created = (await acctRepo.allIncludingArchived()).firstWhere(
      (a) => a.name == 'Paytm Wallet',
    );
    expect(created.type, AccountType.wallet);

    await tester.tap(rowAction('Paytm Wallet', Icons.edit_outlined));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Edit account'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('entity-name-field')), 'Paytm');
    await tapSave(tester);
    expect(find.text('Account updated'), findsOneWidget);
    expect(find.text('Paytm'), findsOneWidget);

    // Archived accounts drop out of the active picker stream but stay here.
    await tester.tap(rowAction('Paytm', Icons.archive_outlined));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Account archived'), findsOneWidget);
    final active = await acctRepo.allIncludingArchived();
    expect(active.firstWhere((a) => a.name == 'Paytm').isArchived, isTrue);
    final visible = await (db.select(
      db.accounts,
    )..where((a) => a.isArchived.equals(false))).get();
    expect(visible.any((a) => a.name == 'Paytm'), isFalse);

    await clearSnackbars(tester);
    await unmount(tester);
  });
}
