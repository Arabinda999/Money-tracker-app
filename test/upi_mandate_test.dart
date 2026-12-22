import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/prefs/settings_store.dart';
import 'package:dhan_diary/data/providers.dart';
import 'package:dhan_diary/data/repositories/upi_mandate_repository.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/domain/models/upi_mandate.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';
import 'package:dhan_diary/features/upi_mandates/upi_mandate_providers.dart';

import 'db_helper.dart';

UpiMandateSchedule _s({
  required int id,
  required String merchant,
  required DateTime nextDebit,
  int amountMinor = 10000,
  MandateFrequency frequency = MandateFrequency.monthly,
  bool isActive = true,
  String? note,
  bool isFromStatement = false,
}) => UpiMandateSchedule(
  id: id,
  merchant: merchant,
  amountMinor: amountMinor,
  frequency: frequency,
  anchorDateKey: '2026-01-01',
  note: note,
  isActive: isActive,
  isFromStatement: isFromStatement,
  nextDebit: nextDebit,
);

Future<List<UpiMandate>> _firstMandates(ProviderContainer container) {
  final completer = Completer<List<UpiMandate>>();
  late final ProviderSubscription<AsyncValue<List<UpiMandate>>> sub;
  sub = container.listen(upiMandatesProvider, (_, next) {
    if (next.hasValue && !completer.isCompleted) {
      completer.complete(next.requireValue);
    }
  });
  container.read(upiMandatesProvider);
  return completer.future
      .timeout(const Duration(seconds: 5))
      .whenComplete(sub.close);
}

Future<List<UpiMandateSuggestion>> _firstSuggestions(
  ProviderContainer container,
) {
  final completer = Completer<List<UpiMandateSuggestion>>();
  late final ProviderSubscription<AsyncValue<List<UpiMandateSuggestion>>> sub;
  sub = container.listen(mandateSuggestionsProvider, (_, next) {
    if (next.hasValue && !completer.isCompleted) {
      completer.complete(next.requireValue);
    }
  });
  container.read(mandateSuggestionsProvider);
  return completer.future
      .timeout(const Duration(seconds: 5))
      .whenComplete(sub.close);
}

Future<int> _addTx(
  AppDatabase db, {
  required String merchant,
  String? note,
  int amountMinor = 79900,
  String dateKey = '2026-12-20',
  DataSource source = DataSource.import,
  TxKind kind = TxKind.expense,
  int? deletedAt,
}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  return db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          kind: kind,
          amountMinor: amountMinor,
          accountId: 1,
          dateKey: dateKey,
          occurredAt: now,
          note: Value(note),
          merchant: Value(merchant),
          currency: 'INR',
          source: Value(source),
          createdAt: now,
          updatedAt: now,
          deletedAt: Value(deletedAt),
        ),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UpiMandateMath', () {
    test('monthly equivalent averages each frequency cycle', () {
      expect(UpiMandateMath.monthsPerCycle(MandateFrequency.monthly), 1);
      expect(UpiMandateMath.monthsPerCycle(MandateFrequency.quarterly), 3);
      expect(UpiMandateMath.monthsPerCycle(MandateFrequency.halfYearly), 6);
      expect(UpiMandateMath.monthsPerCycle(MandateFrequency.yearly), 12);

      expect(
        UpiMandateMath.monthlyEquivalentMinor(79900, MandateFrequency.monthly),
        79900,
      );
      expect(
        UpiMandateMath.monthlyEquivalentMinor(
          900000,
          MandateFrequency.quarterly,
        ),
        300000,
      );
      expect(
        UpiMandateMath.monthlyEquivalentMinor(
          1200000,
          MandateFrequency.halfYearly,
        ),
        200000,
      );
      expect(
        UpiMandateMath.monthlyEquivalentMinor(2400000, MandateFrequency.yearly),
        200000,
      );
      expect(
        UpiMandateMath.monthlyEquivalentMinor(100, MandateFrequency.quarterly),
        33,
      );
      expect(
        UpiMandateMath.monthlyEquivalentMinor(0, MandateFrequency.monthly),
        0,
      );
      expect(
        UpiMandateMath.monthlyEquivalentMinor(-500, MandateFrequency.monthly),
        0,
      );
    });

    test('cycle dates keep the anchor day and clamp month ends', () {
      final anchor = DateTime(2026, 1, 31);
      expect(
        UpiMandateMath.cycleDate(anchor, MandateFrequency.monthly, 0),
        DateTime(2026, 1, 31),
      );
      expect(
        UpiMandateMath.cycleDate(anchor, MandateFrequency.monthly, 1),
        DateTime(2026, 2, 28),
      );
      expect(
        UpiMandateMath.cycleDate(anchor, MandateFrequency.monthly, 2),
        DateTime(2026, 3, 31),
      );
      expect(
        UpiMandateMath.cycleDate(anchor, MandateFrequency.monthly, 3),
        DateTime(2026, 4, 30),
      );
      expect(
        UpiMandateMath.cycleDate(anchor, MandateFrequency.monthly, -1),
        DateTime(2025, 12, 31),
      );
      expect(
        UpiMandateMath.cycleDate(anchor, MandateFrequency.quarterly, 1),
        DateTime(2026, 4, 30),
      );
      expect(
        UpiMandateMath.cycleDate(anchor, MandateFrequency.quarterly, 2),
        DateTime(2026, 7, 31),
      );
      expect(
        UpiMandateMath.cycleDate(anchor, MandateFrequency.yearly, 1),
        DateTime(2027, 1, 31),
      );
    });

    test(
      'next debit is the first occurrence on or after the reference day',
      () {
        DateTime next(DateTime anchor, MandateFrequency f, DateTime from) =>
            UpiMandateMath.nextDebitOnOrAfter(
              anchor: anchor,
              frequency: f,
              from: from,
            );

        final jan31 = DateTime(2026, 1, 31);
        // Anchor itself is today or in the future.
        expect(
          next(jan31, MandateFrequency.monthly, DateTime(2026, 1, 31)),
          DateTime(2026, 1, 31),
        );
        expect(
          next(jan31, MandateFrequency.monthly, DateTime(2025, 6, 1)),
          jan31,
        );
        // February clamp, then back to the 31st in March.
        expect(
          next(jan31, MandateFrequency.monthly, DateTime(2026, 2, 1)),
          DateTime(2026, 2, 28),
        );
        expect(
          next(jan31, MandateFrequency.monthly, DateTime(2026, 2, 28)),
          DateTime(2026, 2, 28),
        );
        expect(
          next(jan31, MandateFrequency.monthly, DateTime(2026, 3, 1)),
          DateTime(2026, 3, 31),
        );
        expect(
          next(jan31, MandateFrequency.monthly, DateTime(2026, 4, 1)),
          DateTime(2026, 4, 30),
        );
        // Leap year.
        expect(
          next(
            DateTime(2024, 1, 31),
            MandateFrequency.monthly,
            DateTime(2024, 2, 1),
          ),
          DateTime(2024, 2, 29),
        );
        // Quarterly skips by three months.
        expect(
          next(jan31, MandateFrequency.quarterly, DateTime(2026, 2, 1)),
          DateTime(2026, 4, 30),
        );
        expect(
          next(jan31, MandateFrequency.quarterly, DateTime(2026, 5, 1)),
          DateTime(2026, 7, 31),
        );
        // Yearly from 29 Feb clamps to the 28th in non-leap years.
        expect(
          next(
            DateTime(2024, 2, 29),
            MandateFrequency.yearly,
            DateTime(2025, 1, 1),
          ),
          DateTime(2025, 2, 28),
        );
        expect(
          next(
            DateTime(2024, 2, 29),
            MandateFrequency.yearly,
            DateTime(2025, 3, 1),
          ),
          DateTime(2026, 2, 28),
        );
        expect(
          next(
            DateTime(2024, 2, 29),
            MandateFrequency.yearly,
            DateTime(2028, 2, 1),
          ),
          DateTime(2028, 2, 29),
        );

        // The result is never before the reference civil day.
        final samples = [
          (DateTime(2026, 1, 31), DateTime(2026, 12, 22)),
          (DateTime(2025, 5, 15), DateTime(2026, 12, 22)),
          (DateTime(2026, 3, 31), DateTime(2026, 12, 22)),
        ];
        for (final (anchor, from) in samples) {
          for (final f in MandateFrequency.values) {
            final d = next(anchor, f, from);
            expect(d.isBefore(from), isFalse, reason: '$anchor $f $from -> $d');
          }
        }
      },
    );

    test('normalizes merchants and counts civil days', () {
      expect(
        UpiMandateMath.normalizeMerchant('  Airtel   Postpaid '),
        'airtel postpaid',
      );
      expect(
        UpiMandateMath.normalizeMerchant('AIRTEL\tPOSTPAID'),
        'airtel postpaid',
      );
      expect(UpiMandateMath.normalizeMerchant('   '), '');
      expect(
        UpiMandateMath.daysBetween(
          DateTime(2026, 12, 20, 23, 59),
          DateTime(2026, 12, 22, 0, 1),
        ),
        2,
      );
    });
  });

  group('mandate marker suggestions', () {
    test('matches only explicit autopay words', () {
      for (final text in [
        'AUTOPAY Airtel Postpaid',
        'auto pay electricity',
        'auto-pay insurance',
        'E-MANDATE HDFC',
        'emandate Netflix',
        'mandate accepted',
        'NACH debit SIP',
        'ECS payment',
        'standing instruction rent',
        'upi/autopay/swiggy',
      ]) {
        expect(hasMandateMarker(text), isTrue, reason: text);
      }
      for (final text in [
        null,
        '',
        'swiggy lunch',
        'recurring bill',
        'autopayment done',
        'nachos and chips',
        'stand instruction',
        'renewal autopayxyz',
        'electronic clearance',
      ]) {
        expect(hasMandateMarker(text), isFalse, reason: '$text');
      }
    });

    test('keeps one suggestion per merchant using the latest row', () {
      final out = UpiMandateSuggestionEngine.extract([
        const MandateNarration(
          transactionId: 1,
          merchant: 'Airtel',
          note: 'AUTOPAY Airtel',
          amountMinor: 79900,
          dateKey: '2026-12-18',
        ),
        const MandateNarration(
          transactionId: 2,
          merchant: '  airtel  ',
          note: 'e-mandate airtel',
          amountMinor: 84900,
          dateKey: '2026-12-20',
        ),
        const MandateNarration(
          transactionId: 3,
          merchant: 'Zomato',
          note: 'NACH Zomato order',
          amountMinor: 29900,
          dateKey: '2026-12-19',
        ),
        // No explicit marker -> ignored.
        const MandateNarration(
          transactionId: 4,
          merchant: 'Swiggy',
          note: 'weekly lunch',
          amountMinor: 15000,
          dateKey: '2026-12-21',
        ),
        // Non-positive amounts -> ignored.
        const MandateNarration(
          transactionId: 5,
          merchant: 'Zero',
          note: 'AUTOPAY zero',
          amountMinor: 0,
          dateKey: '2026-12-21',
        ),
      ]);

      expect(out, hasLength(2));
      expect(out.first.merchant, 'airtel');
      expect(out.first.amountMinor, 84900);
      expect(out.first.lastSeenDateKey, '2026-12-20');
      expect(out.first.transactionId, 2);
      expect(out.first.key, 'airtel');
      expect(out[1].merchant, 'Zomato');
      expect(out[1].amountMinor, 29900);
      expect(out[1].key, 'zomato');
    });

    test('same day tie uses the higher transaction id and filters sets', () {
      final rows = [
        const MandateNarration(
          transactionId: 8,
          merchant: 'Tata Power',
          note: 'ECS bill',
          amountMinor: 120000,
          dateKey: '2026-12-20',
        ),
        const MandateNarration(
          transactionId: 7,
          merchant: 'Tata Power',
          note: 'AUTOPAY bill',
          amountMinor: 110000,
          dateKey: '2026-12-20',
        ),
        const MandateNarration(
          transactionId: 9,
          merchant: 'Netflix',
          note: 'mandate',
          amountMinor: 19900,
          dateKey: '2026-12-20',
        ),
      ];
      final latest = UpiMandateSuggestionEngine.extract(rows);
      expect(latest.firstWhere((s) => s.key == 'tata power').transactionId, 8);
      expect(
        latest.firstWhere((s) => s.key == 'tata power').amountMinor,
        120000,
      );

      final filtered = UpiMandateSuggestionEngine.extract(
        rows,
        trackedMerchants: {'NETFLIX'},
        dismissedMerchants: {'tata power'},
      );
      expect(filtered, isEmpty);
    });
  });

  group('UpiMandateOverview', () {
    test('groups active by next debit and paused by merchant with totals', () {
      final overview = UpiMandateOverview.from([
        _s(
          id: 1,
          merchant: 'Zeta',
          nextDebit: DateTime(2026, 12, 10),
          amountMinor: 120000,
          frequency: MandateFrequency.quarterly,
        ),
        _s(
          id: 2,
          merchant: 'alpha',
          nextDebit: DateTime(2026, 12, 5),
          amountMinor: 79900,
        ),
        _s(
          id: 3,
          merchant: 'Beta',
          nextDebit: DateTime(2026, 12, 5),
          amountMinor: 240000,
          frequency: MandateFrequency.yearly,
        ),
        _s(
          id: 4,
          merchant: 'Zomato',
          nextDebit: DateTime(2026, 12, 1),
          amountMinor: 99900,
          isActive: false,
        ),
        _s(
          id: 5,
          merchant: 'Airtel Paused',
          nextDebit: DateTime(2026, 12, 2),
          amountMinor: 50000,
          isActive: false,
        ),
      ]);

      expect(overview.active.map((m) => m.merchant).toList(), [
        'alpha',
        'Beta',
        'Zeta',
      ]);
      expect(overview.paused.map((m) => m.merchant).toList(), [
        'Airtel Paused',
        'Zomato',
      ]);
      expect(overview.activeCount, 3);
      expect(overview.pausedCount, 2);
      expect(overview.totalCount, 5);
      expect(overview.nextDebit?.merchant, 'alpha');
      expect(overview.monthlyEquivalentMinor, 79900 + 20000 + 40000);
      expect(overview.isEmpty, isFalse);
      expect(UpiMandateOverview.empty.isEmpty, isTrue);
      expect(UpiMandateOverview.empty.nextDebit, isNull);
      expect(UpiMandateOverview.empty.monthlyEquivalentMinor, 0);
    });

    test('Schedule.fromRow clamps the anchor to the next valid date', () {
      final schedule = UpiMandateSchedule.fromRow(
        id: 7,
        merchant: 'Rent',
        amountMinor: 1500000,
        frequency: MandateFrequency.monthly,
        anchorDateKey: '2026-01-31',
        note: null,
        isActive: true,
        isFromStatement: false,
        today: DateTime(2026, 2, 10),
      );
      expect(schedule.nextDebit, DateTime(2026, 2, 28));
    });
  });

  group('upi mandate strings', () {
    test('exist in en/hi/or with placeholders substituted', () {
      final en = AppStrings('en');
      final hi = AppStrings('hi');
      final or = AppStrings('or');

      String sample(AppStrings s) => [
        s.upiMandatesTitle,
        s.upiMandatesSettingsSubtitle,
        s.upiMandatesIntro,
        s.upiMandatesAdd,
        s.upiMandatesSuggestionsTitle(3),
        s.upiMandatesSuggestionsHint,
        s.upiTrack,
        s.upiFromStatement,
        s.upiMandatesSummaryActive,
        s.upiMandatesSummaryMonthly,
        s.upiMandatesSummaryNext,
        s.upiMandatesNoneScheduled,
        s.upiMandatesNextOn('21 Dec 2026'),
        s.upiMandatesPausedLabel,
        s.upiMandatesActiveSection,
        s.upiMandatesPausedSection,
        s.upiMandatesEmptyTitle,
        s.upiMandatesEmptyMessage,
        s.upiMandatesLoadFailed,
        s.upiMandatesPause,
        s.upiMandatesResume,
        s.upiMandatesEdit,
        s.upiMandatesFrequencyMonthly,
        s.upiMandatesFrequencyQuarterly,
        s.upiMandatesFrequencyHalfYearly,
        s.upiMandatesFrequencyYearly,
        s.upiMandatesEditorNew,
        s.upiMandatesEditorEdit,
        s.upiMandatesMerchantLabel,
        s.upiMandatesMerchantHint,
        s.upiMandatesAmountLabel,
        s.upiMandatesFrequencyLabel,
        s.upiMandatesAnchorLabel,
        s.upiMandatesActiveSwitch,
        s.upiMandatesActiveOn,
        s.upiMandatesActiveOff,
        s.upiMandatesNoteLabel,
        s.upiMandatesNoteHint,
        s.upiMandatesMerchantRequired,
        s.upiMandatesSaveFailed,
        s.upiMandatesSaved,
        s.upiMandatesUpdated,
        s.upiMandatesDeleted,
        s.upiMandatesPausedToast,
        s.upiMandatesResumedToast,
        s.upiSuggestionDismissed,
        s.upiMandatesDeleteConfirmTitle,
        s.upiMandatesDeleteConfirmBody,
      ].join('|');

      for (final s in [en, hi, or]) {
        final text = sample(s);
        for (final key in [
          'upiMandatesTitle',
          'upiMandatesSettingsSubtitle',
          'upiMandatesIntro',
          'upiMandatesAdd',
          'upiMandatesSuggestionsTitle',
          'upiMandatesSuggestionsHint',
          'upiTrack',
          'upiFromStatement',
          'upiMandatesSummaryActive',
          'upiMandatesSummaryMonthly',
          'upiMandatesSummaryNext',
          'upiMandatesNoneScheduled',
          'upiMandatesNextOn',
          'upiMandatesPausedLabel',
          'upiMandatesActiveSection',
          'upiMandatesPausedSection',
          'upiMandatesEmptyTitle',
          'upiMandatesEmptyMessage',
          'upiMandatesLoadFailed',
          'upiMandatesPause',
          'upiMandatesResume',
          'upiMandatesEdit',
          'upiMandatesFrequencyMonthly',
          'upiMandatesFrequencyQuarterly',
          'upiMandatesFrequencyHalfYearly',
          'upiMandatesFrequencyYearly',
          'upiMandatesEditorNew',
          'upiMandatesEditorEdit',
          'upiMandatesMerchantLabel',
          'upiMandatesMerchantHint',
          'upiMandatesAmountLabel',
          'upiMandatesFrequencyLabel',
          'upiMandatesAnchorLabel',
          'upiMandatesActiveSwitch',
          'upiMandatesActiveOn',
          'upiMandatesActiveOff',
          'upiMandatesNoteLabel',
          'upiMandatesNoteHint',
          'upiMandatesMerchantRequired',
          'upiMandatesSaveFailed',
          'upiMandatesSaved',
          'upiMandatesUpdated',
          'upiMandatesDeleted',
          'upiMandatesPausedToast',
          'upiMandatesResumedToast',
          'upiSuggestionDismissed',
          'upiMandatesDeleteConfirmTitle',
          'upiMandatesDeleteConfirmBody',
        ]) {
          expect(text, isNot(contains(key)));
        }
        expect(text, isNot(contains('{')));
        expect(text, isNot(contains('}')));
        expect(s.upiMandatesSuggestionsTitle(3), contains('3'));
        expect(s.upiMandatesNextOn('21 Dec 2026'), contains('21 Dec 2026'));
      }
      expect(en.upiMandatesTitle, 'UPI autopay');
      expect(en.upiMandatesSuggestionsTitle(2), 'From your statements (2)');
      expect(en.upiMandatesNextOn('21 Dec 2026'), 'Next debit 21 Dec 2026');
      expect(hi.upiMandatesTitle, isNot(en.upiMandatesTitle));
      expect(or.upiMandatesTitle, isNot(en.upiMandatesTitle));
      expect(
        hi.upiMandatesFrequencyYearly,
        isNot(en.upiMandatesFrequencyYearly),
      );
      expect(or.upiTrack, isNot(en.upiTrack));
    });
  });

  group('SettingsStore mandate dismissals', () {
    test('stores normalized keys as JSON and tolerates corrupt data', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SettingsStore(prefs);

      expect(store.dismissedMandateSuggestions, isEmpty);

      await store.addDismissedMandateSuggestion('  Airtel   Postpaid ');
      await store.addDismissedMandateSuggestion('ZOMATO');
      await store.addDismissedMandateSuggestion('airtel postpaid');
      expect(store.dismissedMandateSuggestions, {'airtel postpaid', 'zomato'});
      final decoded = jsonDecode(
        prefs.getString('dismissed_mandate_suggestions_v1')!,
      );
      expect(decoded, isA<List<dynamic>>());
      expect(decoded, ['airtel postpaid', 'zomato']);

      await store.clearDismissedMandateSuggestions();
      expect(store.dismissedMandateSuggestions, isEmpty);

      await store.addDismissedMandateSuggestion('   ');
      expect(store.dismissedMandateSuggestions, isEmpty);

      await prefs.setString('dismissed_mandate_suggestions_v1', '{bad json');
      expect(store.dismissedMandateSuggestions, isEmpty);
    });
  });

  group('UpiMandateRepository', () {
    late AppDatabase db;
    late UpiMandateRepository repo;

    setUp(() async {
      db = createTestDb();
      await seedBasic(db);
      repo = UpiMandateRepository(db);
    });

    tearDown(() => db.close());

    test('creates, orders, updates, toggles and deletes rows', () async {
      final id1 = await repo.create(
        merchant: '  Airtel  ',
        amountMinor: 79900,
        frequency: MandateFrequency.monthly,
        anchorDate: DateTime(2026, 1, 31),
        note: '12-month plan',
        isFromStatement: true,
      );
      final id2 = await repo.create(
        merchant: 'Netflix',
        amountMinor: 19900,
        frequency: MandateFrequency.yearly,
        anchorDate: DateTime(2026, 2, 1),
        isActive: false,
      );

      final initial = await repo.watchAll().first;
      expect(initial.map((m) => m.id).toList(), [id1, id2]);
      expect(initial.first.merchant, 'Airtel');
      expect(initial.first.amountMinor, 79900);
      expect(initial.first.frequency, MandateFrequency.monthly);
      expect(initial.first.anchorDateKey, '2026-01-31');
      expect(initial.first.note, '12-month plan');
      expect(initial.first.isActive, isTrue);
      expect(initial.first.isFromStatement, isTrue);
      expect(initial.first.isDemo, isFalse);
      expect(initial[1].note, isNull);
      expect(initial[1].isActive, isFalse);
      expect(initial[1].isFromStatement, isFalse);

      await repo.updateFields(
        id: id1,
        merchant: ' Airtel Fiber ',
        amountMinor: 99900,
        frequency: MandateFrequency.quarterly,
        anchorDate: DateTime(2026, 4, 30),
        note: null,
        isActive: false,
      );
      final updated = (await repo.byId(id1))!;
      expect(updated.merchant, 'Airtel Fiber');
      expect(updated.amountMinor, 99900);
      expect(updated.frequency, MandateFrequency.quarterly);
      expect(updated.anchorDateKey, '2026-04-30');
      expect(updated.note, isNull);
      expect(updated.isActive, isFalse);
      expect(updated.isFromStatement, isTrue);
      expect(updated.updatedAt, greaterThanOrEqualTo(updated.createdAt));

      // Paused rows sort by anchor date ascending, then id.
      expect((await repo.allOnce()).map((m) => m.id).toList(), [id2, id1]);

      await repo.setActive(id1, true);
      expect((await repo.byId(id1))!.isActive, isTrue);
      expect((await repo.allOnce()).map((m) => m.id).toList(), [id1, id2]);

      await repo.delete(id1);
      expect(await repo.byId(id1), isNull);
      expect((await repo.allOnce()).single.id, id2);
    });
  });

  group('upi mandate providers', () {
    late AppDatabase db;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = createTestDb();
      await seedBasic(db);
    });

    tearDown(() => db.close());

    ProviderContainer container() {
      final c = ProviderContainer(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('upiMandatesProvider streams local rows', () async {
      final repo = UpiMandateRepository(db);
      await repo.create(
        merchant: 'Airtel',
        amountMinor: 79900,
        frequency: MandateFrequency.monthly,
        anchorDate: DateTime(2026, 12, 5),
      );
      final sample = await _firstMandates(container());
      expect(sample, hasLength(1));
      expect(sample.single.merchant, 'Airtel');
    });

    test(
      'suggestions use only imported, live expense rows with markers',
      () async {
        await _addTx(
          db,
          merchant: 'Airtel',
          note: 'AUTOPAY Airtel',
          amountMinor: 79900,
          dateKey: '2026-12-18',
        );
        await _addTx(
          db,
          merchant: '  airtel  ',
          note: 'e-mandate airtel',
          amountMinor: 84900,
          dateKey: '2026-12-20',
        );
        await _addTx(
          db,
          merchant: 'Zomato',
          note: 'NACH Zomato order',
          amountMinor: 29900,
          dateKey: '2026-12-19',
        );
        // Ignored rows: no marker, manual source, income, deleted, zero.
        await _addTx(db, merchant: 'Swiggy', note: 'weekly lunch');
        await _addTx(
          db,
          merchant: 'ManualPay',
          note: 'AUTOPAY manual',
          source: DataSource.manual,
        );
        await _addTx(
          db,
          merchant: 'Salary Co',
          note: 'NACH salary',
          kind: TxKind.income,
        );
        await _addTx(
          db,
          merchant: 'DeletedPay',
          note: 'AUTOPAY deleted',
          deletedAt: 123,
        );
        await _addTx(
          db,
          merchant: 'ZeroPay',
          note: 'AUTOPAY zero',
          amountMinor: 0,
        );

        final out = await _firstSuggestions(container());
        expect(out, hasLength(2));
        expect(out.first.merchant, 'airtel');
        expect(out.first.amountMinor, 84900);
        expect(out.first.lastSeenDateKey, '2026-12-20');
        expect(out[1].merchant, 'Zomato');
        expect(out[1].amountMinor, 29900);
      },
    );

    test(
      'tracked and dismissed merchants are filtered, dismissal persists',
      () async {
        SharedPreferences.setMockInitialValues({
          'dismissed_mandate_suggestions_v1': jsonEncode(['airtel']),
        });
        prefs = await SharedPreferences.getInstance();
        final repo = UpiMandateRepository(db);
        await repo.create(
          merchant: 'NETFLIX',
          amountMinor: 19900,
          frequency: MandateFrequency.monthly,
          anchorDate: DateTime(2026, 12, 5),
          isActive: false,
        );
        await _addTx(db, merchant: 'Airtel', note: 'AUTOPAY Airtel');
        await _addTx(db, merchant: 'Zomato', note: 'NACH Zomato');
        await _addTx(db, merchant: 'Netflix', note: 'mandate Netflix');

        final c = container();
        final out = await _firstSuggestions(c);
        expect(out.map((s) => s.merchant).toList(), ['Zomato']);

        await c
            .read(dismissedMandateSuggestionsProvider.notifier)
            .dismiss(' ZOMATO ');
        expect(c.read(dismissedMandateSuggestionsProvider), contains('zomato'));
        expect(
          SettingsStore(prefs).dismissedMandateSuggestions,
          containsAll(['airtel', 'zomato']),
        );
        c.invalidate(mandateSuggestionsProvider);
        expect(await _firstSuggestions(c), isEmpty);
      },
    );

    test('scheduleMandates resolves next debits for the tracker', () async {
      final repo = UpiMandateRepository(db);
      await repo.create(
        merchant: 'Rent',
        amountMinor: 1500000,
        frequency: MandateFrequency.monthly,
        anchorDate: DateTime(2026, 1, 31),
        isFromStatement: true,
      );
      final rows = await repo.allOnce();
      final schedules = scheduleMandates(rows, DateTime(2026, 2, 10));
      expect(schedules, hasLength(1));
      expect(schedules.single.nextDebit, DateTime(2026, 2, 28));
      expect(schedules.single.merchant, 'Rent');
      expect(schedules.single.isFromStatement, isTrue);
    });
  });
}
