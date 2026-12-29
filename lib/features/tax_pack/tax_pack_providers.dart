import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../tax_saver/tax_saver_providers.dart';
import 'tax_pack_export_service.dart';
import 'tax_pack_models.dart';

/// Stateless builder/saver for the tax pack PDF.
final taxPackExportServiceProvider = Provider<TaxPackExportService>((ref) {
  return const TaxPackExportService();
});

/// Tax pack rollup for the financial year currently selected on the
/// Tax saver screen (falls back to the current FY).
final taxPackDataProvider = FutureProvider<TaxPackData>((ref) async {
  final fy = ref.watch(selectedTaxFyProvider);
  final summary = await ref.watch(taxSaverProvider).compute(fyStartYear: fy);
  return TaxPackData(
    fyStartYear: summary.fyStartYear,
    sections: summary.sections,
    generatedAt: DateTime.now(),
  );
});
