import '../../data/repositories/recurring_detection_service.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/db/app_database.dart';
import '../models/enums.dart';

/// Result of a subscription audit.
class SubscriptionAudit {
  /// All subscription-type recurring patterns detected.
  final List<RecurringPattern> subscriptions;

  /// Total monthly cost of all active subscriptions (in minor units).
  final int totalMonthlyMinor;

  /// Number of active subscriptions.
  final int count;

  /// Price hike alerts, one per subscription that has a hike.
  final List<PriceHikeAlert> alerts;

  const SubscriptionAudit({
    required this.subscriptions,
    required this.totalMonthlyMinor,
    required this.count,
    required this.alerts,
  });

  /// Whether there are any price hike alerts.
  bool get hasAlerts => alerts.isNotEmpty;

  /// Total monthly cost formatted as INR string.
  String get totalMonthlyFormatted =>
      '₹${(totalMonthlyMinor / 100).toStringAsFixed(0)}';
}

/// A price hike alert for a subscription.
class PriceHikeAlert {
  /// The subscription pattern this alert is for.
  final RecurringPattern pattern;

  /// The period where the hike was detected (the newer, higher amount).
  final DateTime periodDate;

  /// The amount in the hike period (minor units).
  final int hikeAmountMinor;

  /// The baseline amount (average of previous periods, minor units).
  final int baselineAmountMinor;

  /// The percentage increase (e.g., 0.12 = 12%).
  final double percentIncrease;

  /// Severity: 'warning' (5-15%) or 'critical' (>15%).
  final String severity;

  const PriceHikeAlert({
    required this.pattern,
    required this.periodDate,
    required this.hikeAmountMinor,
    required this.baselineAmountMinor,
    required this.percentIncrease,
    required this.severity,
  });

  /// Human-readable description.
  String get description {
    final pct = (percentIncrease * 100).round();
    return '${pattern.merchant}: ₹${(baselineAmountMinor / 100).toStringAsFixed(0)} → ₹${(hikeAmountMinor / 100).toStringAsFixed(0)} (+$pct%)';
  }
}

/// Pure-Dart service that audits subscription patterns for price hikes.
class SubscriptionAuditor {
  static const double _hikeThreshold = 0.05; // 5%
  static const double _criticalThreshold = 0.15; // 15%

  /// Audits the given recurring patterns for subscriptions and price hikes.
  ///
  /// [patterns] - All recurring patterns from RecurringDetectionService
  /// Returns a SubscriptionAudit with totals and any price hike alerts.
  SubscriptionAudit audit(List<RecurringPattern> patterns) {
    // Filter to subscription-type patterns (expense only, subscription-like merchants)
    final subscriptions = patterns.where(_isSubscription).toList();

    // Calculate total monthly cost
    int totalMonthlyMinor = 0;
    for (final sub in subscriptions) {
      totalMonthlyMinor += _monthlyAmountMinor(sub);
    }

    // Detect price hikes for each subscription
    final alerts = <PriceHikeAlert>[];
    for (final sub in subscriptions) {
      final hikeAlerts = _detectHikes(sub);
      alerts.addAll(hikeAlerts);
    }

    // Sort alerts by severity (critical first) then by percent increase
    alerts.sort((a, b) {
      final severityOrder = {'critical': 0, 'warning': 1};
      final sa = severityOrder[a.severity] ?? 2;
      final sb = severityOrder[b.severity] ?? 2;
      if (sa != sb) return sa.compareTo(sb);
      return b.percentIncrease.compareTo(a.percentIncrease);
    });

    return SubscriptionAudit(
      subscriptions: subscriptions,
      totalMonthlyMinor: totalMonthlyMinor,
      count: subscriptions.length,
      alerts: alerts,
    );
  }

  /// Determines if a pattern is a subscription (expense, recurring, subscription-like merchant).
  bool _isSubscription(RecurringPattern pattern) {
    if (pattern.kind != TxKind.expense) return false;
    if (pattern.occurrenceCount < 3) return false;

    final merchant = pattern.merchant.toLowerCase();
    return merchant.contains('netflix') ||
        merchant.contains('spotify') ||
        merchant.contains('prime') ||
        merchant.contains('hotstar') ||
        merchant.contains('sony liv') ||
        merchant.contains('zee5') ||
        merchant.contains('jiocinema') ||
        merchant.contains('disney') ||
        merchant.contains('apple music') ||
        merchant.contains('apple tv') ||
        merchant.contains('youtube premium') ||
        merchant.contains('youtube music') ||
        merchant.contains('google one') ||
        merchant.contains('icloud') ||
        merchant.contains('microsoft 365') ||
        merchant.contains('office 365') ||
        merchant.contains('adobe') ||
        merchant.contains('canva') ||
        merchant.contains('notion') ||
        merchant.contains('figma') ||
        merchant.contains('github') ||
        merchant.contains('gitlab') ||
        merchant.contains('vercel') ||
        merchant.contains('netlify') ||
        merchant.contains('heroku') ||
        merchant.contains('aws') ||
        merchant.contains('google cloud') ||
        merchant.contains('azure') ||
        merchant.contains('digitalocean') ||
        merchant.contains('subscript') ||
        merchant.contains('membership') ||
        merchant.contains('patreon') ||
        merchant.contains('onlyfans') ||
        merchant.contains('medium') ||
        merchant.contains('nytimes') ||
        merchant.contains('wsj') ||
        merchant.contains('economist') ||
        merchant.contains('bloomberg') ||
        merchant.contains('ft.com') ||
        merchant.contains('reuters') ||
        merchant.contains('linkedin premium') ||
        merchant.contains('x premium') ||
        merchant.contains('twitter blue');
  }

  /// Calculates the monthly equivalent amount for a pattern.
  int _monthlyAmountMinor(RecurringPattern pattern) {
    switch (pattern.frequency) {
      case Frequency.daily:
        return pattern.amountMinor * 30;
      case Frequency.weekly:
        return pattern.amountMinor * 4;
      case Frequency.monthly:
        return pattern.amountMinor * pattern.interval;
      case Frequency.yearly:
        return (pattern.amountMinor / pattern.interval / 12).round();
    }
  }

  /// Detects price hikes in a subscription's source transactions.
  List<PriceHikeAlert> _detectHikes(RecurringPattern pattern) {
    final alerts = <PriceHikeAlert>[];

    // Need at least 4 occurrences to compare (3 for baseline + 1 to compare)
    if (pattern.sourceTransactions.length < 4) return alerts;

    // Sort transactions by date
    final txs = List<Transaction>.from(pattern.sourceTransactions);
    txs.sort((a, b) => a.dateKey.compareTo(b.dateKey));

    // Use a rolling window: compare each transaction to the average of previous 3
    for (var i = 3; i < txs.length; i++) {
      final current = txs[i];
      final previous = txs.sublist(i - 3, i);

      final baseline = previous.map((t) => t.amountMinor).reduce((a, b) => a + b) / 3;
      final currentAmt = current.amountMinor.toDouble();

      if (baseline <= 0) continue;

      final increase = (currentAmt - baseline) / baseline;

      if (increase >= _hikeThreshold) {
        final severity = increase >= _criticalThreshold ? 'critical' : 'warning';
        alerts.add(PriceHikeAlert(
          pattern: pattern,
          periodDate: AppDateKeys.parse(current.dateKey),
          hikeAmountMinor: current.amountMinor,
          baselineAmountMinor: baseline.round(),
          percentIncrease: increase,
          severity: severity,
        ));
      }
    }

    return alerts;
  }
}
