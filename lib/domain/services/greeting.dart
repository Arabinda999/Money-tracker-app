import '../../core/constants/tips.dart';
import '../../core/formatting/app_date.dart';

/// Time-aware greeting text (no name; the caller appends the user's name).
String timeGreeting(int hour) {
  if (hour >= 5 && hour < 12) return 'Good morning';
  if (hour >= 12 && hour < 17) return 'Good afternoon';
  if (hour >= 17 && hour < 21) return 'Good evening';
  return 'Good night';
}

/// Deterministic daily tip — same all day, rotates by day of year.
String dailyTip(DateTime now, {List<String> tips = financeTips}) {
  if (tips.isEmpty) return '';
  return tips[AppDate.dayOfYear(now) % tips.length];
}
