import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';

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
