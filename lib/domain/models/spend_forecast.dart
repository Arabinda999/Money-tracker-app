/// 30-day spending forecast for the Home hero.
///
/// A deliberately small, pure projection: average daily spend so far this
/// financial month extended to the end of the month. No database access, no
/// trend detection, no seasonality - and never presented as a guarantee (the
/// UI marks it with "≈" and "Estimate from N days so far").
///
/// Formula (see docs/CALCULATIONS.md):
///
///   projected = spentSoFar * totalDays / daysElapsed
///
/// Rounded to the nearest paise using integer arithmetic.
///
/// Hidden (returns null) when there is not enough data to say anything
/// useful:
///  * fewer than [minDays] (5) days elapsed in the financial month, or
///  * today is the last day of the window (nothing left to forecast), or
///  * nothing has been spent yet in the window.
class SpendForecast {
  /// Minimum elapsed days before a forecast is shown.
  static const int minDays = 5;

  final int spentMinor;

  /// Days of the financial month already elapsed, including today.
  final int daysElapsed;

  /// Days in the whole financial month (28-31).
  final int totalDays;

  /// Projected month-end spending in paise, rounded to the nearest paise.
  final int projectedMinor;

  const SpendForecast._({
    required this.spentMinor,
    required this.daysElapsed,
    required this.totalDays,
    required this.projectedMinor,
  });

  /// Returns null when there is not enough data for an honest estimate.
  static SpendForecast? maybe({
    required int spentMinor,
    required int daysElapsed,
    required int totalDays,
  }) {
    if (spentMinor <= 0) return null;
    if (totalDays <= 0) return null;
    if (daysElapsed < minDays) return null;
    if (daysElapsed >= totalDays) return null;
    final projected =
        (spentMinor * totalDays + daysElapsed ~/ 2) ~/ daysElapsed;
    return SpendForecast._(
      spentMinor: spentMinor,
      daysElapsed: daysElapsed,
      totalDays: totalDays,
      projectedMinor: projected,
    );
  }
}
