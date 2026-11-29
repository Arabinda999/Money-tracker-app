import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db.dart';

/// True once a profile row exists (onboarding complete).
final bootstrapProvider = FutureProvider<bool>((ref) async {
  final db = ref.watch(dbProvider);
  final profile =
      await (db.select(db.profiles)..limit(1)).getSingleOrNull();
  return profile != null;
});
