import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';

/// Live, newest-first net-worth snapshots.
final netWorthSnapshotsProvider = StreamProvider<List<NetWorthSnapshot>>(
  (ref) => ref.watch(netWorthRepoProvider).watchAll(),
);
