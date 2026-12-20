import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'tips_models.dart';

/// Path of the versioned tip catalog bundled with the app.
const String kTipsAssetPath = 'assets/tips/tips_v1.json';

/// Loads the tip catalog once per app run. Tests override this provider with
/// a synthetic catalog so widget tests stay independent of the asset bundle.
final tipsCatalogProvider = FutureProvider<TipCatalog>((ref) async {
  final raw = await rootBundle.loadString(kTipsAssetPath);
  return TipCatalog.parse(raw);
});
