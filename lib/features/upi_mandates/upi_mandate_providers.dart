import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/upi_mandate.dart';
import '../settings/theme_controller.dart';

/// Local live list of UPI autopay / mandate rows (roadmap B6).
final upiMandatesProvider = StreamProvider<List<UpiMandate>>(
  (ref) => ref.watch(upiMandateRepoProvider).watchAll(),
);

/// Dismissed suggestion keys (normalized merchants), persisted on this device
/// only through [SettingsStore.dismissedMandateSuggestions].
class DismissedMandateSuggestionsController extends Notifier<Set<String>> {
  @override
  Set<String> build() =>
      ref.watch(settingsStoreProvider).dismissedMandateSuggestions;

  Future<void> dismiss(String merchantKey) async {
    final key = UpiMandateMath.normalizeMerchant(merchantKey);
    if (key.isEmpty) return;
    await ref.read(settingsStoreProvider).addDismissedMandateSuggestion(key);
    state = {...state, key};
  }
}

final dismissedMandateSuggestionsProvider =
    NotifierProvider<DismissedMandateSuggestionsController, Set<String>>(
      DismissedMandateSuggestionsController.new,
    );

/// Reviewable suggestions derived from imported expense narrations that carry
/// an explicit autopay marker (roadmap B6).
///
/// This is marker-based and separate from `RecurringDetectionService` /
/// `SubscriptionAuditor`: no recurring-pattern clustering or frequency
/// inference happens here. Nothing is auto-tracked; tracked and dismissed
/// merchants are filtered out.
final mandateSuggestionsProvider = FutureProvider<List<UpiMandateSuggestion>>((
  ref,
) async {
  final mandates = await ref.watch(upiMandatesProvider.future);
  final dismissed = ref.watch(dismissedMandateSuggestionsProvider);
  final db = ref.watch(dbProvider);

  final rows =
      await (db.select(db.transactions)..where(
            (t) =>
                t.kind.equalsValue(TxKind.expense) &
                t.source.equalsValue(DataSource.import) &
                t.deletedAt.isNull() &
                t.amountMinor.isBiggerThanValue(0),
          ))
          .get();

  return UpiMandateSuggestionEngine.extract(
    [
      for (final row in rows)
        MandateNarration(
          transactionId: row.id,
          merchant: row.merchant,
          note: row.note,
          amountMinor: row.amountMinor,
          dateKey: row.dateKey,
        ),
    ],
    trackedMerchants: {for (final m in mandates) m.merchant},
    dismissedMerchants: dismissed,
  );
});

/// Resolves stored rows against [today] for display sorting and summaries.
List<UpiMandateSchedule> scheduleMandates(
  Iterable<UpiMandate> rows,
  DateTime today,
) {
  return [
    for (final m in rows)
      UpiMandateSchedule.fromRow(
        id: m.id,
        merchant: m.merchant,
        amountMinor: m.amountMinor,
        frequency: m.frequency,
        anchorDateKey: m.anchorDateKey,
        note: m.note,
        isActive: m.isActive,
        isFromStatement: m.isFromStatement,
        today: today,
      ),
  ];
}
