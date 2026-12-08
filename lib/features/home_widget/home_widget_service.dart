import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../../domain/models/home_summary.dart';

/// Snapshot rendered by the Android home-screen widget.
///
/// The widget never reads the database itself: Dart computes the month figures
/// (the same ones Home shows), keeps privacy in mind, and pushes a small JSON
/// payload to the native side.
class MoneyWidgetData {
  final String monthLabel;
  final int expenseMinor;
  final int incomeMinor;
  final bool privacy;

  const MoneyWidgetData({
    required this.monthLabel,
    required this.expenseMinor,
    required this.incomeMinor,
    required this.privacy,
  });

  factory MoneyWidgetData.fromSummary(
    HomeSummary summary, {
    required bool privacy,
  }) {
    return MoneyWidgetData(
      monthLabel: summary.monthLabel,
      expenseMinor: summary.expenseMinor,
      incomeMinor: summary.incomeMinor,
      privacy: privacy,
    );
  }

  int get savingsMinor => incomeMinor - expenseMinor;

  /// Keys are read by `MoneyWidgetProvider.kt`; keep them in sync.
  Map<String, Object?> toJson() => {
        'monthLabel': monthLabel,
        'monthExpenseMinor': expenseMinor,
        'monthIncomeMinor': incomeMinor,
        'savingsMinor': savingsMinor,
        'privacy': privacy,
      };
}

/// Small seam so the service is unit-testable without a platform channel.
abstract class WidgetBridge {
  bool get isSupported;
  Future<void> update(String payload);

  /// Opens the launcher's "pin widget" prompt when the platform supports it.
  Future<bool> requestPin();
}

/// Android-only bridge to `com.dhandiary.app/widget`.
///
/// Failures are swallowed: a widget must never break the ledger or block a
/// screen. Non-Android platforms simply no-op.
class MethodChannelWidgetBridge implements WidgetBridge {
  static const channel = MethodChannel('com.dhandiary.app/widget');

  const MethodChannelWidgetBridge();

  @override
  bool get isSupported => !kIsWeb && Platform.isAndroid;

  @override
  Future<void> update(String payload) async {
    if (!isSupported) return;
    try {
      await channel.invokeMethod<void>('update', payload);
    } on PlatformException {
      // Widget host unavailable — ignore.
    } on MissingPluginException {
      // Channel not registered in this build — ignore.
    }
  }

  @override
  Future<bool> requestPin() async {
    if (!isSupported) return false;
    try {
      return await channel.invokeMethod<bool>('requestPin') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

class HomeWidgetService {
  final WidgetBridge bridge;

  const HomeWidgetService(this.bridge);

  bool get isSupported => bridge.isSupported;

  Future<void> publish(MoneyWidgetData data) async {
    if (!bridge.isSupported) return;
    await bridge.update(jsonEncode(data.toJson()));
  }

  Future<bool> requestPin() async {
    if (!bridge.isSupported) return false;
    return bridge.requestPin();
  }
}
