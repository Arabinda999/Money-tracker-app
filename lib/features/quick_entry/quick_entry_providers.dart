import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import '../settings/theme_controller.dart' show prefsProvider;
import 'merchant_learning_store.dart';

/// Accounts shown in the quick-entry account picker.
final accountsProvider = StreamProvider<List<Account>>(
  (ref) => ref.watch(accountRepoProvider).watchAll(),
);

/// All categories (both kinds) — the sheet filters by kind.
final allCategoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepoProvider).watchAll(),
);

/// Usage counts for ordering chips (most used first).
final categoryUsageProvider = FutureProvider.autoDispose<Map<int, CategoryUsage>>(
  (ref) => ref.watch(transactionRepoProvider).categoryUsage(),
);

/// One-tap repeat candidates ("Tea ₹20"-style chips).
final quickRepeatsProvider = FutureProvider.autoDispose<List<QuickRepeat>>(
  (ref) => ref.watch(transactionRepoProvider).quickRepeats(),
);

/// Recent (note, category) pairs for habit-based suggestion.
final recentNotePairsProvider =
    FutureProvider.autoDispose<List<(String, int)>>(
  (ref) => ref.watch(transactionRepoProvider).recentNoteCategoryPairs(),
);

/// Device-local merchant → category corrections learned from user overrides.
final merchantLearningProvider = Provider<MerchantLearningStore>(
  (ref) => MerchantLearningStore(ref.watch(prefsProvider)),
);

/// Last used account id — the default for the next entry.
final lastUsedAccountIdProvider = FutureProvider.autoDispose<int?>((ref) async {
  final db = ref.watch(dbProvider);
  final q = db.select(db.transactions)
    ..where((t) => t.deletedAt.isNull())
    ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])
    ..limit(1);
  final rows = await q.get();
  return rows.isEmpty ? null : rows.first.accountId;
});

/// Orders categories: most-used first, then preset order.
List<Category> orderCategories(
  List<Category> categories,
  Map<int, CategoryUsage> usage,
  CategoryKind kind,
) {
  final mine = categories.where((c) => c.kind == kind && !c.isArchived).toList();
  int score(Category c) {
    final u = usage[c.id];
    if (u == null || u.count == 0) return 0;
    return u.count * 1000 + (u.lastUsedAt ~/ 86400000);
  }
  mine.sort((a, b) {
    final s = score(b).compareTo(score(a));
    if (s != 0) return s;
    return a.sortOrder.compareTo(b.sortOrder);
  });
  return mine;
}
