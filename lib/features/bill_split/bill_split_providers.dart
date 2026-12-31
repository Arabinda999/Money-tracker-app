import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';

/// Live, newest-first bill splits.
final billSplitsProvider = StreamProvider<List<BillSplit>>(
  (ref) => ref.watch(billSplitRepoProvider).watchAll(),
);

/// A single bill split, kept live for the settle-up sheet.
final billSplitByIdProvider = StreamProvider.family<BillSplit?, int>(
  (ref, id) => ref.watch(billSplitRepoProvider).watchById(id),
);

/// Members for a given split.
final billSplitMembersProvider =
    StreamProvider.family<List<BillSplitMember>, int>(
      (ref, splitId) => ref.watch(billSplitRepoProvider).watchMembers(splitId),
    );
