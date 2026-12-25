/// Weekly round-up reminder scheduling math (roadmap B7).
///
/// The reminder is an optional local prompt to set aside the week's spare
/// change. It never moves money by itself — no automatic debits.
class RoundUpReminder {
  RoundUpReminder._();

  /// Pref key storing whether the user opted in.
  static const prefsKeyEnabled = 'roundup.reminder.enabled.v1';

  /// Weekly prompt: Monday morning, local time.
  static const weekday = DateTime.monday;
  static const hour = 9;
  static const minute = 0;

  /// Next Monday 09:00 strictly after [now].
  ///
  /// If today is Monday before 09:00, today is returned. At or after 09:00 on
  /// Monday (including exactly 09:00), next week's Monday is returned.
  static DateTime nextPrompt(DateTime now) {
    final daysUntil = (weekday - now.weekday) % 7;
    var candidate = DateTime(
      now.year,
      now.month,
      now.day + daysUntil,
      hour,
      minute,
    );
    if (!candidate.isAfter(now)) {
      candidate = DateTime(
        candidate.year,
        candidate.month,
        candidate.day + 7,
        hour,
        minute,
      );
    }
    return candidate;
  }
}
