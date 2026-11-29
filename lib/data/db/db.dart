import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// App-lifetime database instance. Opened lazily on first read; closed when
/// the provider tree tears down.
final dbProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
