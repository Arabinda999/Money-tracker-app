import 'dart:math' as math;

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../cards/cards_providers.dart';
import '../home/home_providers.dart';
import '../loans/loans_providers.dart';
import 'tips_rotation.dart';

/// Festival / seasonal months (IST) that activate the `festival_season`
/// context rule. Defaults cover Durga Puja–Kartik–Dhanteras–Diwali (Oct/Nov)
/// and Raja–Rath Yatra (June). Change here to tune the season window.
const Set<int> kTipFestivalMonths = {10, 11, 6};

/// Logging streaks (distinct days with at least one transaction, counted
/// across all history) that activate the `streak_milestone` context rule.
const Set<int> kTipStreakMilestones = {7, 14, 30, 50, 100};

/// Number of days after first use during which `first_week` is active.
const int kTipFirstWeekDays = 7;

/// EMI / card due "within" window in days.
const int kTipDueSoonDays = 3;

/// Wall-clock time in IST (UTC+5:30) represented as a UTC [DateTime] so it
/// can be injected as a fake clock in tests without depending on the host
/// timezone.
DateTime istWallClock(DateTime utcNow) {
  final shifted = utcNow.toUtc().add(const Duration(hours: 5, minutes: 30));
  return DateTime.utc(
    shifted.year,
    shifted.month,
    shifted.day,
    shifted.hour,
    shifted.minute,
    shifted.second,
    shifted.millisecond,
  );
}

DateTime _dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

String tipDateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Consecutive logging days ending today (or yesterday if today has no entry).
int loggingStreak(Set<String> loggedDateKeys, DateTime nowIst) {
  var day = _dateOnly(nowIst);
  if (!loggedDateKeys.contains(tipDateKey(day))) {
    day = DateTime.utc(day.year, day.month, day.day - 1);
  }
  var streak = 0;
  while (loggedDateKeys.contains(tipDateKey(day))) {
    streak += 1;
    day = DateTime.utc(day.year, day.month, day.day - 1);
  }
  return streak;
}

/// Pure context-rule layer. Returns the set of active condition keys.
///
/// Rules never shame the user; they only change which *optional* contextual
/// tip is eligible. The rotation engine enforces at most one contextual tip
/// in every 3 picks.
Set<String> evaluateTipContext({
  required DateTime nowIst,
  required bool hasBudget,
  required double budgetUsage,
  required bool emiDueSoon,
  required bool hasEntriesToday,
  required DateTime? firstSeenIst,
  required int? incomeDay,
  required Set<String> loggedDateKeys,
  Set<int> festivalMonths = kTipFestivalMonths,
  Set<int> streakMilestones = kTipStreakMilestones,
  int firstWeekDays = kTipFirstWeekDays,
}) {
  final active = <String>{};

  if (emiDueSoon) active.add('emi_due');
  if (hasBudget && budgetUsage > 0.8) active.add('budget_over_80');

  if (incomeDay != null && incomeDay >= 1) {
    final lastDay = DateTime.utc(nowIst.year, nowIst.month + 1, 0).day;
    final salaryDay = math.min(incomeDay, lastDay);
    if (nowIst.day == salaryDay) active.add('salary_day');
  }

  if (firstSeenIst != null) {
    final elapsed = _dateOnly(nowIst).difference(_dateOnly(firstSeenIst)).inDays;
    if (elapsed >= 0 && elapsed < firstWeekDays) active.add('first_week');
  }

  if (festivalMonths.contains(nowIst.month)) active.add('festival_season');
  if (!hasEntriesToday) active.add('no_entries_today');

  final streak = loggingStreak(loggedDateKeys, nowIst);
  if (streakMilestones.contains(streak)) active.add('streak_milestone');

  return active;
}

/// Dates with at least one non-deleted transaction, newest first.
class TipSignals {
  final Set<String> loggedDateKeys;
  const TipSignals(this.loggedDateKeys);
  static const empty = TipSignals(<String>{});
}

Future<TipSignals> _readSignals(AppDatabase db) async {
  final rows = await db.customSelect(
    'SELECT DISTINCT date_key AS d FROM transactions '
    'WHERE deleted_at IS NULL ORDER BY date_key DESC LIMIT 400',
    readsFrom: {db.transactions},
  ).get();
  return TipSignals({for (final r in rows) r.read<String>('d')});
}

final tipSignalsProvider = StreamProvider<TipSignals>((ref) {
  final db = ref.watch(dbProvider);
  return _tipSignalsStream(db);
});

Stream<TipSignals> _tipSignalsStream(AppDatabase db) async* {
  yield await _readSignals(db);
  await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables({db.transactions}))) {
    yield await _readSignals(db);
  }
}

/// Clock used by tip context + rotation. Returns UTC; IST is derived with
/// [istWallClock]. Tests override this with a fake instant.
final tipClockProvider =
    Provider<DateTime Function()>((_) => () => DateTime.now().toUtc());

bool _withinDueWindow(String? dueDateKey, DateTime nowIst) {
  if (dueDateKey == null) return false;
  final due = DateTime.tryParse(dueDateKey);
  if (due == null) return false;
  final diff = _dateOnly(due).difference(_dateOnly(nowIst)).inDays;
  // Overdue or due within the next [kTipDueSoonDays] days.
  return diff <= kTipDueSoonDays;
}

/// Active context conditions for the current IST time and app data.
final tipContextProvider = Provider<Set<String>>((ref) {
  final nowIst = istWallClock(ref.watch(tipClockProvider)());
  final summary = ref.watch(homeSummaryProvider).asData?.value;
  final loans = ref.watch(loansViewProvider).asData?.value;
  final cards = ref.watch(cardsViewProvider).asData?.value;
  final profile = ref.watch(profileProvider).asData?.value;
  final signals = ref.watch(tipSignalsProvider).asData?.value;
  final prefs = ref.watch(prefsProvider);
  final firstSeenMs = prefs.getInt(TipPrefsKeys.firstSeenAt);

  var dueSoon = false;
  if (loans != null) {
    for (final c in loans.loans) {
      if (c.loan.status != LoanStatus.active) continue;
      if (_withinDueWindow(c.summary.nextInstallment?.dueDate, nowIst)) {
        dueSoon = true;
        break;
      }
    }
  }
  if (!dueSoon && cards != null) {
    for (final c in cards.cards) {
      if (_withinDueWindow(c.openBill?.dueDate, nowIst)) {
        dueSoon = true;
        break;
      }
    }
  }

  final logged = signals?.loggedDateKeys ?? const <String>{};
  final todayKey = tipDateKey(nowIst);
  return evaluateTipContext(
    nowIst: nowIst,
    hasBudget: summary?.hasBudget ?? false,
    budgetUsage: summary?.budgetUsage ?? 0,
    emiDueSoon: dueSoon,
    hasEntriesToday: logged.contains(todayKey),
    firstSeenIst: firstSeenMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(firstSeenMs, isUtc: true),
    incomeDay: profile?.incomeDay,
    loggedDateKeys: logged,
  );
});
