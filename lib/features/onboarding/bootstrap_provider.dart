import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db.dart';

/// How long the first database read may take before the UI offers recovery
/// instead of sitting on the splash forever. A healthy cold open is well under
/// a second; anything near this bound means something is wedged.
const Duration kBootstrapTimeout = Duration(seconds: 15);

/// True once a profile row exists (onboarding complete).
final bootstrapProvider = FutureProvider<bool>((ref) async {
  final db = ref.watch(dbProvider);
  final profile = await (db.select(
    db.profiles,
  )..limit(1)).getSingleOrNull().timeout(kBootstrapTimeout);
  return profile != null;
});
