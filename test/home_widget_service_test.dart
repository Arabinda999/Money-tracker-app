import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/home_summary.dart';
import 'package:arabinda_money/features/home_widget/home_widget_providers.dart';
import 'package:arabinda_money/features/home_widget/home_widget_service.dart';

class _FakeBridge implements WidgetBridge {
  @override
  final bool isSupported;
  final List<String> payloads = [];
  final bool pinSupported;

  _FakeBridge({this.isSupported = true, this.pinSupported = true});

  @override
  Future<void> update(String payload) async => payloads.add(payload);

  @override
  Future<bool> requestPin() async => isSupported && pinSupported;
}

HomeSummary _summary({
  int incomeMinor = 5000000,
  int expenseMinor = 1200000,
}) {
  return HomeSummary(
    incomeMinor: incomeMinor,
    expenseMinor: expenseMinor,
    budgetMinor: 0,
    hasBudget: false,
    daysElapsed: 10,
    daysLeft: 20,
    monthLabel: 'November 2026',
  );
}

void main() {
  group('MoneyWidgetData', () {
    test('maps the home summary and computes savings', () {
      final data = MoneyWidgetData.fromSummary(
        _summary(incomeMinor: 5000000, expenseMinor: 1200000),
        privacy: false,
      );

      expect(data.monthLabel, 'November 2026');
      expect(data.incomeMinor, 5000000);
      expect(data.expenseMinor, 1200000);
      expect(data.savingsMinor, 3800000);
      expect(data.privacy, isFalse);
    });

    test('savings can be negative when spending exceeds income', () {
      final data = MoneyWidgetData.fromSummary(
        _summary(incomeMinor: 100000, expenseMinor: 250000),
        privacy: false,
      );

      expect(data.savingsMinor, -150000);
    });

    test('carries privacy through to the payload', () {
      final data = MoneyWidgetData.fromSummary(_summary(), privacy: true);

      expect(data.privacy, isTrue);
      expect(data.toJson()['privacy'], isTrue);
    });

    test('serializes the keys the Android provider reads', () {
      final json = MoneyWidgetData.fromSummary(
        _summary(incomeMinor: 5000000, expenseMinor: 1200000),
        privacy: false,
      ).toJson();

      expect(json, {
        'monthLabel': 'November 2026',
        'monthExpenseMinor': 1200000,
        'monthIncomeMinor': 5000000,
        'savingsMinor': 3800000,
        'privacy': false,
      });
    });
  });

  group('HomeWidgetService', () {
    test('publishes one JSON payload through the bridge', () async {
      final bridge = _FakeBridge();
      final service = HomeWidgetService(bridge);

      await service.publish(
        MoneyWidgetData.fromSummary(_summary(), privacy: false),
      );

      expect(bridge.payloads, hasLength(1));
      final decoded = jsonDecode(bridge.payloads.single) as Map<String, dynamic>;
      expect(decoded['monthExpenseMinor'], 1200000);
      expect(decoded['monthIncomeMinor'], 5000000);
      expect(decoded['monthLabel'], 'November 2026');
    });

    test('does nothing on unsupported platforms', () async {
      final bridge = _FakeBridge(isSupported: false);
      final service = HomeWidgetService(bridge);

      expect(service.isSupported, isFalse);
      await service.publish(MoneyWidgetData.fromSummary(_summary(), privacy: false));

      expect(bridge.payloads, isEmpty);
    });

    test('reports the bridge capability', () {
      expect(HomeWidgetService(_FakeBridge()).isSupported, isTrue);
      expect(HomeWidgetService(_FakeBridge(isSupported: false)).isSupported, isFalse);
    });

    test('requestPin delegates to a supporting bridge', () async {
      final bridge = _FakeBridge();

      expect(await HomeWidgetService(bridge).requestPin(), isTrue);
    });

    test('requestPin returns false when the launcher cannot pin', () async {
      final bridge = _FakeBridge(pinSupported: false);

      expect(await HomeWidgetService(bridge).requestPin(), isFalse);
    });

    test('requestPin is a no-op on unsupported platforms', () async {
      final bridge = _FakeBridge(isSupported: false);

      expect(await HomeWidgetService(bridge).requestPin(), isFalse);
    });
  });

  test('provider exposes the configured bridge', () {
    final bridge = _FakeBridge();
    final container = ProviderContainer(
      overrides: [widgetBridgeProvider.overrideWithValue(bridge)],
    );
    addTearDown(container.dispose);

    expect(container.read(homeWidgetServiceProvider).bridge, same(bridge));
  });
}
