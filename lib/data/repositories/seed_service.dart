import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../../core/constants/category_presets.dart';

/// Inserts sensible default accounts/categories the first time the app is
/// personalised. Safe to call repeatedly — only fills empty tables.
class SeedService {
  final AppDatabase db;
  SeedService(this.db);

  Future<void> seedDefaults() async {
    if (await _accountCount() == 0) {
      final now = DateTime.now().millisecondsSinceEpoch;
      await db.batch((b) {
        for (final (i, a) in defaultAccounts.indexed) {
          b.insert(
            db.accounts,
            AccountsCompanion.insert(
              name: a.name,
              type: a.type,
              emoji: a.emoji,
              colorValue: a.color,
              sortOrder: Value(i),
              createdAt: now,
            ),
          );
        }
      });
    }

    if (await _categoryCount() == 0) {
      final all = [...defaultExpenseCategories, ...defaultIncomeCategories];
      await db.batch((b) {
        for (final c in all) {
          b.insert(
            db.categories,
            CategoriesCompanion.insert(
              name: c.name,
              kind: c.kind,
              emoji: c.emoji,
              colorValue: c.color,
              sortOrder: Value(c.sort),
              isDefault: const Value(true),
              keywords: Value(c.keywords),
            ),
          );
        }
      });
    }
  }

  Future<int> _accountCount() async {
    final c = db.accounts.id.count();
    final q = db.selectOnly(db.accounts)..addColumns([c]);
    return (await q.getSingle()).read(c) ?? 0;
  }

  Future<int> _categoryCount() async {
    final c = db.categories.id.count();
    final q = db.selectOnly(db.categories)..addColumns([c]);
    return (await q.getSingle()).read(c) ?? 0;
  }
}
