import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/repositories.dart';
import 'package:arabinda_money/domain/models/enums.dart';

import 'db_helper.dart';

/// Phase 4 budget repository: upsert semantics (one budget per target),
/// delete + restore for undo, envelope sums and joined watches.
void main() {
  late AppDatabase db;
  late BudgetRepository repo;

  setUp(() async {
    db = createTestDb();
    await seedBasic(db);
    repo = BudgetRepository(db);
  });

  tearDown(() => db.close());

  test('upsert creates, then updates the same row (no duplicates)', () async {
    // Overall budget (categoryId = null).
    await repo.upsert(categoryId: null, amountMinor: 2500000, rollover: false);
    expect((await repo.watchAll().first).length, 1);
    final overall = await repo.overallActive();
    expect(overall!.amountMinor, 2500000);

    // Re-upsert overall → update, not a second row.
    await repo.upsert(categoryId: null, amountMinor: 3000000, rollover: true);
    final all = await repo.watchAll().first;
    expect(all.length, 1);
    expect(all.single.amountMinor, 3000000);
    expect(all.single.rollover, isTrue);

    // Per-category envelope for Food.
    final food = await idOfCategory(db, 'Food');
    await repo.upsert(categoryId: food, amountMinor: 300000, rollover: false);
    expect((await repo.watchAll().first).length, 2);

    // Re-upsert Food → same row updated.
    await repo.upsert(categoryId: food, amountMinor: 350000, rollover: true);
    final rows = await repo.watchAll().first;
    expect(rows.length, 2);
    final foodRow = rows.firstWhere((b) => b.categoryId == food);
    expect(foodRow.amountMinor, 350000);
    expect(foodRow.rollover, isTrue);
  });

  test('deleteById removes, restoreRow re-inserts the payload', () async {
    final food = await idOfCategory(db, 'Food');
    await repo.upsert(categoryId: food, amountMinor: 300000, rollover: true);
    final before = (await repo.watchAll().first).single;

    await repo.deleteById(before.id);
    expect(await repo.watchAll().first, isEmpty);

    await repo.restoreRow(before);
    final after = (await repo.watchAll().first).single;
    // Payload restored intact (the id may be reused by SQLite on an empty
    // table — undo only promises the same budget back).
    expect(after.categoryId, before.categoryId);
    expect(after.amountMinor, before.amountMinor);
    expect(after.rollover, before.rollover);
    expect(after.isActive, isTrue);
  });

  test('sumActiveEnvelopes counts only per-category rows', () async {
    await repo.upsert(categoryId: null, amountMinor: 2500000, rollover: false);
    expect(await repo.sumActiveEnvelopes(), 0);

    final food = await idOfCategory(db, 'Food');
    final transport = await idOfCategory(db, 'Transport');
    await repo.upsert(categoryId: food, amountMinor: 300000, rollover: false);
    await repo.upsert(
        categoryId: transport, amountMinor: 120000, rollover: false);
    expect(await repo.sumActiveEnvelopes(), 420000);
  });

  test('activeWithCategoriesOnce: overall first, categories joined',
      () async {
    final food = await idOfCategory(db, 'Food');
    await repo.upsert(categoryId: food, amountMinor: 300000, rollover: false);
    await repo.upsert(categoryId: null, amountMinor: 2500000, rollover: false);

    final rows = await repo.activeWithCategoriesOnce();
    expect(rows, hasLength(2));
    final (overallRow, overallCat) = rows[0];
    expect(overallRow.categoryId, isNull);
    expect(overallCat, isNull); // overall has no category join
    final (foodRow, foodCat) = rows[1];
    expect(foodRow.categoryId, food);
    expect(foodCat!.name, 'Food');
    expect(foodCat.kind, CategoryKind.expense);
  });
}
