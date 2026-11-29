import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/repositories/recurring_detection_service.dart';
import '../../domain/models/enums.dart';

/// Stream of detected recurring patterns, refreshed on demand.
final recurringPatternsProvider = FutureProvider<List<RecurringPattern>>((ref) async {
  final service = ref.watch(recurringDetectionProvider);
  return service.detectPatterns();
});

/// Controller for triggering pattern detection and creating reminders.
final recurringDetectionControllerProvider =
    Provider<RecurringDetectionController>((ref) {
  return RecurringDetectionController(ref);
});

/// Controller for recurring detection actions.
class RecurringDetectionController {
  final Ref _ref;

  RecurringDetectionController(this._ref);

  /// Refreshes the pattern detection.
  Future<void> refresh() async {
    _ref.invalidate(recurringPatternsProvider);
  }

  /// Creates a reminder from a detected pattern.
  Future<int?> createReminderFromPattern(RecurringPattern pattern) async {
    final repo = _ref.read(reminderRepoProvider);
    final params = _ref.read(recurringDetectionProvider).patternToReminderParams(pattern);
    return repo.create(
      title: params['title'] as String,
      kind: params['kind'] as ReminderKind,
      dueDate: params['dueDate'] as DateTime,
      amountMinor: params['amountMinor'] as int,
      dueTime: params['dueTime'] as String,
      leads: params['leads'] as List<int>,
      repeat: params['repeat'] as RepeatKind,
      linkType: params['linkType'] as String?,
      linkId: params['linkId'] as int?,
    );
  }

  /// Dismisses a pattern (marks as reviewed/not interested).
  /// For now, we just don't show it again in this session.
  /// In a full implementation, we'd persist dismissed patterns.
  void dismissPattern(RecurringPattern pattern) {
    // TODO: Persist dismissed patterns to preferences
  }
}