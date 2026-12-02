import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/features/gold/gold_providers.dart';
import 'package:arabinda_money/features/gold/gold_rate_service.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

Future<ProviderContainer> _container(SharedPreferences prefs) async {
  final container = ProviderContainer(
    overrides: [prefsProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('starts at the documented fallback when no rate was saved', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = await _container(prefs);

    expect(container.read(goldRateProvider), kDefaultGoldRatePerGramMinor);
    final service = container.read(goldRateServiceProvider);
    expect(service.savedRate, isNull);
    expect(service.isStale, isTrue);
  });

  test('a saved rate survives a restart (provider reads prefs)', () async {
    SharedPreferences.setMockInitialValues({
      kGoldRateCacheKey: 725000,
      kGoldRateCacheTimeKey: DateTime.now().millisecondsSinceEpoch,
    });
    final prefs = await SharedPreferences.getInstance();
    final container = await _container(prefs);

    expect(container.read(goldRateProvider), 725000);
    expect(container.read(goldRateServiceProvider).isStale, isFalse);
  });

  test('setManualRate persists and publishes the rate', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = await _container(prefs);
    final service = container.read(goldRateServiceProvider);

    await service.setManualRate(725000);

    expect(container.read(goldRateProvider), 725000);
    expect(prefs.getInt(kGoldRateCacheKey), 725000);
    expect(service.savedRate, 725000);
    expect(service.isStale, isFalse);
  });

  test(
    'rejects non-positive rates instead of valuing the portfolio at zero',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = await _container(prefs);
      final service = container.read(goldRateServiceProvider);

      await expectLater(service.setManualRate(0), throwsArgumentError);
      await expectLater(service.setManualRate(-1), throwsArgumentError);
      expect(container.read(goldRateProvider), kDefaultGoldRatePerGramMinor);
    },
  );

  test('reload picks up a rate written outside the provider', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = await _container(prefs);
    final service = container.read(goldRateServiceProvider);

    await prefs.setInt(kGoldRateCacheKey, 700000);
    await prefs.setInt(
      kGoldRateCacheTimeKey,
      DateTime.now().millisecondsSinceEpoch,
    );
    service.reload();

    expect(container.read(goldRateProvider), 700000);
  });

  test('a rate older than the staleness window is flagged', () async {
    final old = DateTime.now()
        .subtract(const Duration(hours: kGoldRateStaleAfterHours + 1))
        .millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({
      kGoldRateCacheKey: 700000,
      kGoldRateCacheTimeKey: old,
    });
    final prefs = await SharedPreferences.getInstance();
    final container = await _container(prefs);

    expect(container.read(goldRateServiceProvider).isStale, isTrue);
  });
}
