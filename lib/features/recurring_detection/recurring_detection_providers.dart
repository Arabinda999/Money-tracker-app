import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/repositories/recurring_detection_service.dart';
import '../../domain/models/enums.dart';
import '../settings/theme_controller.dart';

/// Provider for the dismissed recurring patterns store.
final dismissedRecurringPatternsProvider = Provider<List<String>>((ref) {
  final store = ref.watch(settingsStoreProvider);
  return store.dismissedRecurringPatterns;
});

/// Controller for managing dismissed recurring patterns.
final dismissedRecurringPatternsControllerProvider =
    Provider<DismissedRecurringPatternsController>((ref) {
  return DismissedRecurringPatternsController(ref);
});

/// Controller for dismissed recurring patterns actions.
class DismissedRecurringPatternsController {
  final Ref _ref;

  DismissedRecurringPatternsController(this._ref);

  /// Adds a pattern to the dismissed list.
  Future<void> addDismissedPattern(RecurringPattern pattern) async {
    final store = _ref.read(settingsStoreProvider);
    final key = _patternKey(pattern);
    await store.addDismissedRecurringPattern(key);
    // Invalidate to refresh the UI
    _ref.invalidate(dismissedRecurringPatternsProvider);
    _ref.invalidate(recurringPatternsProvider);
  }

  /// Clears all dismissed patterns.
  Future<void> clearAll() async {
    final store = _ref.read(settingsStoreProvider);
    await store.clearDismissedRecurringPatterns();
    _ref.invalidate(dismissedRecurringPatternsProvider);
    _ref.invalidate(recurringPatternsProvider);
  }

  /// Generates a unique key for a pattern.
  String _patternKey(RecurringPattern pattern) {
    return '${pattern.merchant}|${pattern.categoryId ?? ''}|${pattern.amountMinor}|${pattern.frequency.index}|${pattern.interval}';
  }
}

/// Stream of detected recurring patterns, refreshed on demand.
/// Filters out dismissed patterns.
final recurringPatternsProvider = FutureProvider<List<RecurringPattern>>((ref) async {
  final service = ref.watch(recurringDetectionProvider);
  final dismissedKeys = ref.watch(dismissedRecurringPatternsProvider).toSet();
  
  final allPatterns = await service.detectPatterns();
  
  // Filter out dismissed patterns
  return allPatterns.where((pattern) {
    final key = '${pattern.merchant}|${pattern.categoryId ?? ''}|${pattern.amountMinor}|${pattern.frequency.index}|${pattern.interval}';
    return !dismissedKeys.contains(key);
  }).toList();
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
  /// Persists the dismissal so it won't appear again.
  Future<void> dismissPattern(RecurringPattern pattern) async {
    final dismissedController = _ref.read(dismissedRecurringPatternsControllerProvider);
    await dismissedController.addDismissedPattern(pattern);
  }
}
