import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/repositories/tax_saver_service.dart';

/// Financial year currently shown on the Tax saver screen (start year, e.g.
/// 2026 for FY 2026-27). Defaults to the current FY.
final selectedTaxFyProvider =
    NotifierProvider<TaxFyController, int>(TaxFyController.new);

class TaxFyController extends Notifier<int> {
  @override
  int build() => TaxSaverService.currentFyStartYear(DateTime.now());

  void select(int year) => state = year;
}

/// Three selectable financial years: current, previous, and the one before.
final taxFyOptionsProvider = Provider<List<int>>((ref) {
  final current = TaxSaverService.currentFyStartYear(DateTime.now());
  return [current, current - 1, current - 2];
});

/// Rollup for the currently selected financial year.
final taxSaverSummaryProvider = FutureProvider<TaxSaverSummary>((ref) {
  final fy = ref.watch(selectedTaxFyProvider);
  return ref.watch(taxSaverProvider).compute(fyStartYear: fy);
});
