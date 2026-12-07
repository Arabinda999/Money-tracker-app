enum SnapshotKind {
  daily,
  weekly,
  monthly,
  manual;

  String get wire => name;
  static SnapshotKind parse(String value) => SnapshotKind.values.firstWhere(
    (k) => k.wire == value,
    orElse: () => SnapshotKind.manual,
  );

  String get label => switch (this) {
    SnapshotKind.daily => 'Daily',
    SnapshotKind.weekly => 'Weekly',
    SnapshotKind.monthly => 'Monthly',
    SnapshotKind.manual => 'Manual',
  };
}

class SnapshotInfo {
  final int id;
  final SnapshotKind kind;
  final DateTime createdAtUs;
  const SnapshotInfo({
    required this.id,
    required this.kind,
    required this.createdAtUs,
  });
}

/// Grandfather-father-son retention: 7 daily, 4 weekly, 6 monthly. Manual
/// snapshots are never deleted automatically.
const int kKeepDaily = 7;
const int kKeepWeekly = 4;
const int kKeepMonthly = 6;

List<int> selectSnapshotsToDelete(Iterable<SnapshotInfo> snapshots) {
  final byKind = <SnapshotKind, List<SnapshotInfo>>{};
  for (final s in snapshots) {
    (byKind[s.kind] ??= []).add(s);
  }
  final doomed = <int>[];
  void trim(SnapshotKind kind, int keep) {
    final list = byKind[kind];
    if (list == null) return;
    list.sort((a, b) => b.createdAtUs.compareTo(a.createdAtUs));
    for (var i = keep; i < list.length; i++) {
      doomed.add(list[i].id);
    }
  }

  trim(SnapshotKind.daily, kKeepDaily);
  trim(SnapshotKind.weekly, kKeepWeekly);
  trim(SnapshotKind.monthly, kKeepMonthly);
  return doomed;
}

/// Which planned snapshots are due on [now]? A daily snapshot is due once per
/// calendar day; weekly on Monday; monthly on the 1st. Manual is user-driven.
class SnapshotDue {
  final bool daily;
  final bool weekly;
  final bool monthly;
  const SnapshotDue({
    required this.daily,
    required this.weekly,
    required this.monthly,
  });
}

SnapshotDue snapshotsDue({
  required DateTime now,
  required DateTime? lastDaily,
  required DateTime? lastWeekly,
  required DateTime? lastMonthly,
}) {
  bool olderThanDay(DateTime? last) =>
      last == null ||
      DateTime(
            now.year,
            now.month,
            now.day,
          ).difference(DateTime(last.year, last.month, last.day)).inDays >
          0;
  bool sameWeek(DateTime a, DateTime b) {
    final startA = DateTime(
      a.year,
      a.month,
      a.day,
    ).subtract(Duration(days: a.weekday - 1));
    final startB = DateTime(
      b.year,
      b.month,
      b.day,
    ).subtract(Duration(days: b.weekday - 1));
    return startA == startB;
  }

  bool sameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  return SnapshotDue(
    daily: olderThanDay(lastDaily),
    weekly:
        now.weekday == DateTime.monday &&
        (lastWeekly == null || !sameWeek(lastWeekly, now)),
    monthly:
        now.day == 1 && (lastMonthly == null || !sameMonth(lastMonthly, now)),
  );
}
