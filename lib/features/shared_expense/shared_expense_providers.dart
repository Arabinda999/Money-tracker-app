import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';

// Shared splits state provider — watches all splits with owedMinor/settled flags
final sharedSplitsProvider = StreamProvider<List<BillSplit>>((ref) {
  final repo = ref.watch(billSplitRepoProvider);
  return repo.watchSharedSplits();
});

// Shared split members provider — watches members for a given split
final sharedSplitMembersProvider = StreamProvider.family<List<BillSplitMember>, int>((ref, splitId) {
  final repo = ref.watch(billSplitRepoProvider);
  return repo.watchMembers(splitId);
});

// Shared split balance provider — net balance for a split
final sharedSplitBalanceProvider = StreamProvider.family<int, int>((ref, splitId) {
  final repo = ref.watch(billSplitRepoProvider);
  return repo.watchSharedBalance(splitId);
});