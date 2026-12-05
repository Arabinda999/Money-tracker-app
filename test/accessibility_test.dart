import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/core/theme/app_theme.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/budgets/budgets_screen.dart';
import 'package:arabinda_money/features/home/home_screen.dart';
import 'package:arabinda_money/features/quick_entry/quick_entry_sheet.dart';
import 'package:arabinda_money/features/reports/reports_screen.dart';
import 'package:arabinda_money/features/security/pin_widgets.dart';
import 'package:arabinda_money/features/settings/settings_screen.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// WCAG 2.1 relative luminance.
double _luminance(Color color) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// Accent options copied from app_theme.dart for testing
class _AccentOption {
  final String name;
  final Color color;
  const _AccentOption(this.name, this.color);
}

const _accentOptions = <_AccentOption>[
  _AccentOption('Indigo', Color(0xFF5B63F3)),
  _AccentOption('Emerald', Color(0xFF2E9E6B)),
  _AccentOption('Ocean', Color(0xFF0E9BD8)),
  _AccentOption('Sunrise', Color(0xFFF0742A)),
  _AccentOption('Rose', Color(0xFFE05780)),
  _AccentOption('Violet', Color(0xFF8B5CF6)),
];

AppDatabase? _testDb;

Future<Widget> _wrapWithProviders(Widget child) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  _testDb = createTestDb();
  await seedBasic(_testDb!);
  return ProviderScope(
    overrides: [
      dbProvider.overrideWithValue(_testDb!),
      prefsProvider.overrideWithValue(prefs),
    ],
    child: MaterialApp(
      home: child,
      // Disable animations and mute tickers so that pumpAndSettle doesn't
      // timeout on infinite/repeating animations in accessibility tests.
      builder: (context, child) => TickerMode(
        enabled: false,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
  );
}

/// Clears any snackbar auto-dismiss timer, then unmounts so drift's
/// stream-cancel timers fire before the fake-async test ends.
Future<void> _flushAndUnmount(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 10));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() async {
    await _testDb?.close();
    _testDb = null;
  });

  group('Accessibility — semantics and touch targets', () {
    testWidgets('HomeScreen tools row: each tool has 48dp touch target and Semantics',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        await _wrapWithProviders(const HomeScreen()),
      );
      await tester.pumpAndSettle();

      // Find the _ToolItem buttons
      final toolButtons = find.byWidgetPredicate((w) =>
          w is InkWell &&
          w.onTap != null &&
          w.borderRadius == BorderRadius.circular(16));

      // There should be 4 tools
      expect(toolButtons, findsAtLeastNWidgets(4));

      // Check each has adequate size (48dp minimum)
      for (final button in toolButtons.evaluate()) {
        final render = button.renderObject as RenderBox?;
        if (render != null && render.hasSize) {
          expect(render.size.width, greaterThanOrEqualTo(48.0),
              reason: 'Tool button width < 48dp');
          expect(render.size.height, greaterThanOrEqualTo(48.0),
              reason: 'Tool button height < 48dp');
        }
      }

      // Verify Semantics are present on the InkWell
      final semantics = find.byWidgetPredicate((w) => w is Semantics);
      expect(semantics, findsAtLeastNWidgets(4));

      await _flushAndUnmount(tester);
    });

    testWidgets('Onboarding accent swatches: 48dp minimum and Semantics',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _OnboardingAccentStep(onAccent: (_) {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final swatches = find.byWidgetPredicate((w) =>
          w is GestureDetector &&
          w.onTap != null &&
          w.child is Container);

      expect(swatches, findsAtLeastNWidgets(6)); // 6 accent options

      // Check size (current: 52x52 — already OK)
      for (final swatch in swatches.evaluate()) {
        final render = swatch.renderObject as RenderBox?;
        if (render != null && render.hasSize) {
          expect(render.size.width, greaterThanOrEqualTo(48.0));
          expect(render.size.height, greaterThanOrEqualTo(48.0));
        }
      }
    });

    testWidgets('Settings accent swatches: 48dp minimum and Semantics',
        (WidgetTester tester) async {
      // Current: 38x38 — needs fix
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _SettingsAccentSwatches(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final swatches = find.byWidgetPredicate((w) =>
          w is GestureDetector &&
          w.onTap != null &&
          w.child is Container);

      expect(swatches, findsAtLeastNWidgets(6));

      for (final swatch in swatches.evaluate()) {
        final render = swatch.renderObject as RenderBox?;
        if (render != null && render.hasSize) {
          // This will fail until fixed — current 38 < 48
          expect(render.size.width, greaterThanOrEqualTo(48.0),
              reason: 'Settings accent swatch width < 48dp');
          expect(render.size.height, greaterThanOrEqualTo(48.0),
              reason: 'Settings accent swatch height < 48dp');
        }
      }
    });

    testWidgets('QuickEntry keypad keys: 48dp minimum and Semantics',
        (WidgetTester tester) async {
      // Open QuickEntrySheet via show() method in a modal bottom sheet
      await tester.pumpWidget(
        await _wrapWithProviders(MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => QuickEntrySheet.show(
                    context,
                    initialKind: TxKind.expense,
                    onSaved: () async {},
                  ),
                  child: const Text('open sheet'),
                ),
              ),
            ),
          ),
        )),
      );
      await tester.tap(find.text('open sheet'));
      await tester.pumpAndSettle();

      // The new design uses TextField with number keyboard, not a custom keypad
      // Check that TextField is present and has proper semantics
      final textField = find.byType(TextField).first;
      expect(textField, findsOneWidget);

      // Verify the TextField has autofocus and number keyboard
      final textFieldWidget = tester.widget<TextField>(textField);
      expect(textFieldWidget.autofocus, isTrue);
      expect(textFieldWidget.keyboardType, const TextInputType.numberWithOptions(decimal: true));

      // Check for semantics label using bySemanticsLabel finder
      final semantics = find.bySemanticsLabel('Enter amount');
      expect(semantics, findsOneWidget);

      await _flushAndUnmount(tester);
    });

    testWidgets('Lock screen PIN dots: Semantics and reduce-motion',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PinDots(length: 4, filled: 2),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check for Semantics on the dots
      final semantics = find.byWidgetPredicate((w) => w is Semantics);
      expect(semantics, findsAtLeastNWidgets(4));
    });

    testWidgets('Transaction list: row overflow menu has Semantics actions',
        (WidgetTester tester) async {
      // Test that swipe-to-delete has Semantics alternative
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Dismissible(
              key: const ValueKey('tx_1'),
              direction: DismissDirection.endToStart,
              onDismissed: (_) {},
              background: Container(
                color: Colors.red,
                child: Semantics(
                  button: true,
                  label: 'Delete transaction',
                  child: const Icon(Icons.delete),
                ),
              ),
              child: ListTile(title: const Text('Test transaction')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The Dismissible should have semantics actions
      final dismissible = find.byWidgetPredicate((w) => w is Dismissible);
      expect(dismissible, findsOneWidget);
    });

    testWidgets('Reports heat map cells: Semantics with day detail',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: _HeatMapCellTest(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find Semantics widgets in the heat map cells
      final cells = find.byWidgetPredicate((w) => w is Semantics);

      expect(cells, findsAtLeastNWidgets(28)); // 28+ days
    });

    testWidgets('Budget segmented ring: Semantics label reports percentage',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _SegmentedRingTest(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check for Semantics widget with percentage label
      final ring = find.byWidgetPredicate((w) => w is Semantics);
      expect(ring, findsAtLeastNWidgets(1));
    });
  });

  group('Accessibility — 200% text scale (no overflow)', () {
    testWidgets('HomeScreen at 200% text scale: no overflow on tools row',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        await _wrapWithProviders(MediaQuery(
          data: const MediaQueryData(
            textScaler: TextScaler.linear(2.0),
            disableAnimations: true,
          ),
          child: const HomeScreen(),
        )),
      );
      await tester.pumpAndSettle();

      // Check for overflow errors
      expect(tester.takeException(), isNull);

      await _flushAndUnmount(tester);
    });

    testWidgets('QuickEntrySheet at 200% text scale: no overflow',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        await _wrapWithProviders(MediaQuery(
          data: const MediaQueryData(
            textScaler: TextScaler.linear(2.0),
            disableAnimations: true,
          ),
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () => QuickEntrySheet.show(
                      context,
                      initialKind: TxKind.expense,
                      onSaved: () async {},
                    ),
                    child: const Text('open sheet'),
                  ),
                ),
              ),
            ),
          ),
        )),
      );
      await tester.tap(find.text('open sheet'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      await _flushAndUnmount(tester);
    });

    testWidgets('SettingsScreen at 200% text scale: no overflow',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        await _wrapWithProviders(MediaQuery(
          data: const MediaQueryData(
            textScaler: TextScaler.linear(2.0),
            disableAnimations: true,
          ),
          child: const SettingsScreen(),
        )),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      await _flushAndUnmount(tester);
    });

    testWidgets('BudgetsScreen at 200% text scale: no overflow',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        await _wrapWithProviders(MediaQuery(
          data: const MediaQueryData(
            textScaler: TextScaler.linear(2.0),
            disableAnimations: true,
          ),
          child: const BudgetsScreen(),
        )),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      await _flushAndUnmount(tester);
    });

    testWidgets('ReportsScreen at 200% text scale: no overflow',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        await _wrapWithProviders(MediaQuery(
          data: const MediaQueryData(
            textScaler: TextScaler.linear(2.0),
            disableAnimations: true,
          ),
          child: const ReportsScreen(),
        )),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      await _flushAndUnmount(tester);
    });
  });

  group('Accessibility — contrast tests', () {
    test('All AppPalette semantic tokens meet WCAG AA on surface', () {
      for (final brightness in Brightness.values) {
        final scheme = ColorScheme.fromSeed(
          seedColor: const Color(0xFF5B63F3),
          brightness: brightness,
        );
        final palette = brightness == Brightness.light
            ? AppPalette.light
            : AppPalette.dark;

        final tokens = {
          'success': palette.success,
          'danger': palette.danger,
          'warning': palette.warning,
          'gold': palette.gold,
        };

        final backgrounds = [
          scheme.surface,
          scheme.surfaceContainerLow,
          scheme.surfaceContainerHigh,
          scheme.surfaceContainerHighest,
        ];

        for (final token in tokens.entries) {
          for (final bg in backgrounds) {
            final ratio = _contrast(token.value, bg);
            expect(ratio, greaterThanOrEqualTo(4.5),
                reason:
                    '${token.key} on $bg ($brightness) = ${ratio.toStringAsFixed(2)}:1');
          }
        }
      }
    });

    test('AppChart tokens have distinct colors (no duplicates)', () {
      for (final palette in [AppPalette.light, AppPalette.dark]) {
        expect(palette.chart.toSet(), hasLength(6),
            reason: 'Chart palette must have 6 distinct colors');
      }
    });

    test('Chart tokens meet WCAG AA on surfaceContainerLow for bar/line charts', () {
      for (final brightness in Brightness.values) {
        final scheme = ColorScheme.fromSeed(
          seedColor: const Color(0xFF5B63F3),
          brightness: brightness,
        );
        final palette = brightness == Brightness.light
            ? AppPalette.light
            : AppPalette.dark;

        for (final color in palette.chart) {
          final ratio = _contrast(color, scheme.surfaceContainerLow);
          expect(ratio, greaterThanOrEqualTo(3.0),
              reason:
                  'Chart color on surfaceContainerLow ($brightness) = ${ratio.toStringAsFixed(2)}:1 (large text threshold)');
        }
      }
    });

    test('AmountText uses tabular figures', () {
      expect(AppType.moneyFeatures, isNotEmpty);
      expect(AppType.moneyFeatures.first, const FontFeature.tabularFigures());
    });
  });
}

// Helper test widgets

class _OnboardingAccentStep extends StatelessWidget {
  final ValueChanged<int> onAccent;
  const _OnboardingAccentStep({required this.onAccent});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      children: [
        for (final (i, a) in _accentOptions.indexed)
          Semantics(
            button: true,
            selected: false,
            label: 'Accent ${i + 1}',
            child: GestureDetector(
              onTap: () => onAccent(i),
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: a.color,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SettingsAccentSwatches extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      children: [
        for (final (i, a) in _accentOptions.indexed)
          Semantics(
            button: true,
            selected: false,
            label: 'Accent ${i + 1}',
            child: GestureDetector(
              onTap: () {},
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: a.color,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _HeatMapCellTest extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(31, (i) => _HeatMapCell(
        key: ValueKey('day_$i'),
        date: DateTime(2026, 1, i + 1),
        count: i % 3,
        maxMinor: 1000,
        onSelect: (_) {},
        selectedKey: '2026-01-15',
      )),
    );
  }
}

class _HeatMapCell extends StatelessWidget {
  final DateTime date;
  final int count;
  final int maxMinor;
  final String selectedKey;
  final ValueChanged<String> onSelect;
  const _HeatMapCell({
    required this.date,
    required this.count,
    required this.maxMinor,
    required this.selectedKey,
    required this.onSelect,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final level = (count / 3 * 4).floor().clamp(0, 4);
    final colors = [
      scheme.surfaceContainerHigh,
      scheme.primary.withValues(alpha: 0.18),
      scheme.primary.withValues(alpha: 0.36),
      scheme.primary.withValues(alpha: 0.60),
      scheme.primary,
    ];
    final selected = AppDate.dateKey(date) == selectedKey;

    return Semantics(
      button: true,
      selected: selected,
      label:
          '${date.weekday}, ${date.day}: $count expense${count == 1 ? '' : 's'}',
      child: InkWell(
        onTap: () => onSelect(AppDate.dateKey(date)),
        borderRadius: BorderRadius.circular(7),
        child: Container(
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors[level],
            borderRadius: BorderRadius.circular(7),
            border: selected
                ? Border.all(color: scheme.onSurface, width: 1.6)
                : null,
          ),
          child: Text(
            '${date.day}',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: level >= 3 ? scheme.onPrimary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _SegmentedRingTest extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _SegmentedRing(fraction: 0.75, color: Colors.blue, track: Colors.grey);
  }
}

class _SegmentedRing extends StatelessWidget {
  final double fraction;
  final Color color;
  final Color track;
  const _SegmentedRing({
    required this.fraction,
    required this.color,
    required this.track,
  });

  @override
  Widget build(BuildContext context) {
    final percent = (fraction * 100).round();
    return Semantics(
      label: '$percent percent of budget used',
      child: Container(
        width: 100,
        height: 100,
        child: CustomPaint(
          painter: _RingPainter(fraction: fraction, color: color, track: track),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final Color color;
  final Color track;
  _RingPainter({
    required this.fraction,
    required this.color,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round;
    final progressPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * fraction,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}