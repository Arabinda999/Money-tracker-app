import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db/app_database.dart';
import 'db/db.dart';
import 'repositories/bill_split_repository.dart';
import 'repositories/demo_data_service.dart';
import 'repositories/net_worth_repository.dart';
import 'repositories/asset_repository.dart';
import 'repositories/goal_repository.dart';
import 'repositories/repositories.dart';
import 'repositories/recurring_detection_service.dart';
import 'repositories/tax_saver_service.dart';
import 'repositories/transaction_repository.dart';
import 'repositories/upi_mandate_repository.dart';
import 'repositories/seed_service.dart';
import 'repositories/gold_repository.dart';
import '../domain/services/net_worth_service.dart';
import '../features/import/bank_layout_presets.dart';
import '../features/import/csv_mapping_presets.dart';
import '../features/doc_import/doc_learning.dart';
/// SharedPreferences as a Provider so synchronous watchers can read it.
/// Overridden in main.dart with the actual instance; in tests via db_helper.dart.
final prefsProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('Overridden in main()');
});

/// SharedPreferences as a FutureProvider for async initialization (e.g., streaks).
/// Not overridden — uses the platform default getter.
final prefsFutureProvider = FutureProvider<SharedPreferences>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs;
});

final profileRepoProvider =
    Provider((ref) => ProfileRepository(ref.watch(dbProvider)));
final accountRepoProvider =
    Provider((ref) => AccountRepository(ref.watch(dbProvider)));
final categoryRepoProvider =
    Provider((ref) => CategoryRepository(ref.watch(dbProvider)));
final budgetRepoProvider =
    Provider((ref) => BudgetRepository(ref.watch(dbProvider)));
final loanRepoProvider =
    Provider((ref) => LoanRepository(ref.watch(dbProvider)));
final cardRepoProvider =
    Provider((ref) => CardRepository(ref.watch(dbProvider)));
final reminderRepoProvider =
    Provider((ref) => ReminderRepository(ref.watch(dbProvider)));
final transactionRepoProvider =
    Provider((ref) => TransactionRepository(ref.watch(dbProvider)));
final netWorthRepoProvider =
    Provider((ref) => NetWorthRepository(ref.watch(dbProvider)));
final billSplitRepoProvider =
    Provider((ref) => BillSplitRepository(ref.watch(dbProvider)));
final goldRepoProvider =
    Provider((ref) => GoldRepository(ref.watch(dbProvider)));
final upiMandateRepoProvider =
    Provider((ref) => UpiMandateRepository(ref.watch(dbProvider)));
final assetRepoProvider =
    Provider((ref) => AssetRepository(ref.watch(dbProvider)));
final goalRepoProvider =
    Provider((ref) => GoalRepository(ref.watch(dbProvider)));
final netWorthServiceProvider =
    Provider((ref) => NetWorthService(ref.watch(dbProvider)));
final recurringDetectionProvider = Provider((ref) =>
    RecurringDetectionService(ref.watch(transactionRepoProvider)));
final taxSaverProvider =
    Provider((ref) => TaxSaverService(ref.watch(transactionRepoProvider)));
final seedServiceProvider = Provider((ref) => SeedService(ref.watch(dbProvider)));
final demoServiceProvider =
    Provider((ref) => DemoDataService(ref.watch(dbProvider)));

/// Bank layout preset store for PDF statement parsing.
final bankLayoutPresetStoreProvider = Provider<BankLayoutPresetStore>((ref) {
  return BankLayoutPresetStore(ref.watch(prefsProvider));
});

/// CSV mapping preset store for CSV imports.
final csvMappingPresetStoreProvider = Provider<CsvMappingPresetStore>((ref) {
  return CsvMappingPresetStore(ref.watch(prefsProvider));
});

/// Document extraction learning store (user corrections on review screen).
final docLearningStoreProvider = Provider<DocLearningStore>((ref) {
  return DocLearningStore(ref.watch(prefsProvider));
});

final profileProvider = StreamProvider<Profile?>(
  (ref) => ref.watch(profileRepoProvider).watch(),
);

/// Active accounts snapshot — editor dropdowns only need what exists now.
final accountsOnceProvider = FutureProvider<List<Account>>(
  (ref) => ref.watch(accountRepoProvider).accountsOnce(),
);

/// All categories snapshot — for offline/voice entry fallback.
final categoriesOnceProvider = FutureProvider<List<Category>>(
  (ref) => ref.watch(categoryRepoProvider).categoriesOnce(),
);

/// Simple login streaks stored in SharedPreferences.
class StreakData {
  final int currentLoginStreak;
  final int longestLoginStreak;
  final int totalActiveDays;
  const StreakData({
    required this.currentLoginStreak,
    required this.longestLoginStreak,
    required this.totalActiveDays,
  });
}

final streaksProvider = FutureProvider<StreakData>((ref) async {
  final prefs = await ref.watch(prefsFutureProvider.future);
  final today = DateTime.now();
  final todayKey = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
  final lastDateStr = prefs.getString('last_active_date');
  int current = prefs.getInt('current_login_streak') ?? 0;
  int longest = prefs.getInt('longest_login_streak') ?? 0;
  int total = prefs.getInt('total_active_days') ?? 0;

  if (lastDateStr != todayKey) {
    // New day
    final lastDate = lastDateStr != null
        ? DateTime.tryParse(lastDateStr)
        : null;
    if (lastDate != null) {
      final diff = today.difference(lastDate).inDays;
      if (diff == 1) {
        current += 1;
      } else if (diff > 1) {
        current = 1;
      }
    } else {
      current = 1;
    }
    total += 1;
    if (current > longest) longest = current;

    await prefs.setString('last_active_date', todayKey);
    await prefs.setInt('current_login_streak', current);
    await prefs.setInt('longest_login_streak', longest);
    await prefs.setInt('total_active_days', total);
  }

  return StreakData(
    currentLoginStreak: current,
    longestLoginStreak: longest,
    totalActiveDays: total,
  );
});
