import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/roundup_plan.dart';
import '../reminders/reminders_providers.dart';

/// This month's expense amounts (paise), newest first. Powers the round-up
/// planner on Goals and refreshes whenever a transaction changes.
final roundUpExpensesProvider = StreamProvider.autoDispose<List<int>>((ref) {
  final repo = ref.watch(transactionRepoProvider);
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, 1);
  final end = AppDate.addMonths(start, 1);
  return repo
      .watchFiltered(
        kind: TxKind.expense,
        startKey: AppDate.dateKey(start),
        endKey: AppDate.dateKey(end),
        limit: 5000,
      )
      .map((rows) => [for (final row in rows) row.tx.amountMinor]);
});

/// Reconciles the optional weekly round-up reminder (roadmap B7).
///
/// The amount is this calendar week's spare change at the saved step, so the
/// prompt can say "set aside ₹X this week". When [enabled] is false, or the
/// week has no spare change, the scheduled prompt is cancelled. It never moves
/// money — only the local notification is scheduled or cancelled.
Future<void> syncRoundUpReminder(
  WidgetRef ref, {
  required bool enabled,
  required bool privacy,
  int? stepMinor,
}) async {
  try {
    final scheduler = ref.read(reminderSchedulerProvider);
    if (!enabled) {
      await scheduler.syncRoundUpReminder(
        enabled: false,
        savingsMinor: 0,
        privacy: privacy,
      );
      return;
    }

    final step = stepMinor ??
        RoundUpPlan.normalizeStep(
          ref.read(prefsProvider).getInt(RoundUpPlan.prefsStepKey),
        );
    final now = DateTime.now();
    final start = DateTime(
      now.year,
      now.month,
      now.day - (now.weekday - DateTime.monday),
    );
    final end = DateTime(start.year, start.month, start.day + 7);
    final rows = await ref
        .read(transactionRepoProvider)
        .watchFiltered(
          kind: TxKind.expense,
          startKey: AppDate.dateKey(start),
          endKey: AppDate.dateKey(end),
          limit: 5000,
        )
        .first;
    final plan = RoundUpPlan.fromExpenses([
      for (final row in rows) row.tx.amountMinor,
    ], stepMinor: step);
    await scheduler.syncRoundUpReminder(
      enabled: plan.hasSavings,
      savingsMinor: plan.savingsMinor,
      privacy: privacy,
    );
  } catch (e) {
    // A reminder failure must never block the planner or app startup.
    debugPrint('round-up reminder sync failed: $e');
  }
}
