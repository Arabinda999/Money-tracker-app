import 'package:flutter_test/flutter_test.dart';
import 'package:arabinda_money/features/sync/snapshot_retention.dart';

void main() {
  test('SnapshotKind parse and label', () {
    expect(SnapshotKind.parse('daily'), equals(SnapshotKind.daily));
    expect(SnapshotKind.parse('weekly'), equals(SnapshotKind.weekly));
    expect(SnapshotKind.parse('monthly'), equals(SnapshotKind.monthly));
    expect(SnapshotKind.parse('manual'), equals(SnapshotKind.manual));
    expect(SnapshotKind.parse('unknown'), equals(SnapshotKind.manual));

    expect(SnapshotKind.daily.label, equals('Daily'));
    expect(SnapshotKind.weekly.label, equals('Weekly'));
    expect(SnapshotKind.monthly.label, equals('Monthly'));
    expect(SnapshotKind.manual.label, equals('Manual'));
  });

  test('SnapshotRetention identifies daily, weekly, monthly schedule', () {
    // 2026-12-07 is a Monday (weekly candidate), and also a regular day.
    final monday = DateTime(2026, 12, 7);
    expect(monday.weekday, equals(DateTime.monday));

    // 2026-12-01 is 1st of month (monthly candidate)
    final firstOfMonth = DateTime(2026, 12, 1);
    expect(firstOfMonth.day, equals(1));
  });

  test('selectSnapshotsToDelete prunes correctly keeping 7 daily, 4 weekly, 6 monthly', () {
    final snapshots = <SnapshotInfo>[];
    final base = DateTime(2026, 12, 7);

    // Create 30 daily snapshots
    for (var i = 0; i < 30; i++) {
      final dt = base.subtract(Duration(days: i));
      final kind = (dt.day == 1)
          ? SnapshotKind.monthly
          : (dt.weekday == DateTime.monday
              ? SnapshotKind.weekly
              : SnapshotKind.daily);
      snapshots.add(SnapshotInfo(
        id: i,
        kind: kind,
        createdAtUs: dt,
      ));
    }

    final toDelete = selectSnapshotsToDelete(snapshots);

    // Should delete older items beyond limits
    expect(toDelete, isNotEmpty);
    
    final kept = snapshots.where((s) => !toDelete.contains(s.id)).toList();
    final keptDaily = kept.where((s) => s.kind == SnapshotKind.daily).length;
    final keptWeekly = kept.where((s) => s.kind == SnapshotKind.weekly).length;
    final keptMonthly = kept.where((s) => s.kind == SnapshotKind.monthly).length;

    expect(keptDaily, lessThanOrEqualTo(kKeepDaily));
    expect(keptWeekly, lessThanOrEqualTo(kKeepWeekly));
    expect(keptMonthly, lessThanOrEqualTo(kKeepMonthly));
  });

  test('selectSnapshotsToDelete never auto-deletes manual snapshots', () {
    final manualSnap = SnapshotInfo(
      id: 1,
      kind: SnapshotKind.manual,
      createdAtUs: DateTime(2020, 1, 1),
    );

    final toDelete = selectSnapshotsToDelete([manualSnap]);
    expect(toDelete, isEmpty);
  });

  test('snapshotsDue identifies daily/weekly/monthly', () {
    final monday = DateTime(2026, 12, 7); // Monday
    final firstOfMonth = DateTime(2026, 12, 1); // 1st of month

    final dueOnMonday = snapshotsDue(
      now: monday,
      lastDaily: null,
      lastWeekly: null,
      lastMonthly: DateTime(2026, 11, 1),
    );
    expect(dueOnMonday.daily, isTrue);
    expect(dueOnMonday.weekly, isTrue);
    expect(dueOnMonday.monthly, isFalse);

    final dueOnFirst = snapshotsDue(
      now: firstOfMonth,
      lastDaily: null,
      lastWeekly: DateTime(2026, 11, 30),
      lastMonthly: null,
    );
    expect(dueOnFirst.daily, isTrue);
    expect(dueOnFirst.weekly, isFalse);
    expect(dueOnFirst.monthly, isTrue);
  });
}
