import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/i18n/app_strings.dart';
import 'package:arabinda_money/core/theme/app_theme.dart';
import 'package:arabinda_money/features/shell/app_shell.dart';

/// Bug 2 regression: six destinations on a narrow phone used to wrap
/// "Transactions" onto two lines. Labels are now short and compact, so every
/// label stays on one line at 360/411 dp even with large text.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpNav(
    WidgetTester tester, {
    required double width,
    required double textScale,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(const Color(0xFF5B63F3)),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: const SizedBox.shrink(),
          bottomNavigationBar: AppBottomNav(
            selectedIndex: 1,
            destinations: appNavDestinations(AppStrings('en')),
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final width in const [360.0, 411.0]) {
    testWidgets(
        'bottom-nav labels stay on one line at ${width.toInt()}dp / 200% text',
        (tester) async {
      await pumpNav(tester, width: width, textScale: 2.0);

      // Labels are pinned to a 14 px-tall single-line slot and scaled down
      // inside it, so a wrapped label (which would be ~2x as tall) can never
      // appear.
      for (final label in const [
        'Home',
        'History',
        'Budgets',
        'Loans',
        'Assets',
        'Reports',
      ]) {
        final finder = find.text(label);
        expect(finder, findsOneWidget, reason: '$label missing from nav');
        expect(
          tester.getRect(finder).height,
          lessThanOrEqualTo(15),
          reason: '$label must not wrap at ${width}dp',
        );
        expect(
          tester.getRect(finder).width,
          lessThanOrEqualTo(width / 6),
          reason: '$label must stay inside its tab at ${width}dp',
        );
      }
    });
  }
}
