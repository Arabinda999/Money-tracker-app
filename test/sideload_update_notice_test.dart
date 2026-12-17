import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/constants/app_info.dart';
import 'package:dhan_diary/core/platform/build_identity.dart';
import 'package:dhan_diary/data/providers.dart';
import 'package:dhan_diary/features/settings/sideload_update_notice.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void mockIdentity(String flavor) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(BuildIdentity.channel, (call) async {
      if (call.method != 'getBuildIdentity') return null;
      return <String, Object>{
        'packageName': flavor == 'sideload'
            ? 'com.dhandiary.app.sideload'
            : 'com.dhandiary.app',
        'versionName': appVersion,
        'versionCode': appBuildNumber,
        'certSha256': releaseCertSha256,
        'flavor': flavor,
      };
    });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(BuildIdentity.channel, null);
  });

  Widget host(SharedPreferences prefs) => ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () =>
                    maybeShowSideloadUpdateNotice(context, ref),
                child: const Text('run'),
              ),
            ),
          ),
        ),
      );

  testWidgets('sideload shows the update notice once; backup opens sheet',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    mockIdentity('sideload');
    await tester.pumpWidget(host(prefs));

    await tester.tap(find.text('run'));
    await tester.pumpAndSettle();
    expect(find.text('How updates work'), findsOneWidget);
    expect(find.textContaining('same developer key'), findsOneWidget);
    expect(prefs.getBool(sideloadUpdateNoticeSeenKey), isTrue);

    // "Back up before updating" opens the encrypted backup sheet.
    await tester.tap(find.text('Back up before updating'));
    await tester.pumpAndSettle();
    expect(find.text('How updates work'), findsNothing);
    expect(find.text('Create backup'), findsOneWidget);
    expect(find.text('Restore backup'), findsOneWidget);

    // Dismiss the sheet, run again: the notice must not reappear.
    Navigator.of(tester.element(find.text('Create backup'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('run'));
    await tester.pumpAndSettle();
    expect(find.text('How updates work'), findsNothing);
  });

  testWidgets('play flavor never shows the sideload notice', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    mockIdentity('play');
    await tester.pumpWidget(host(prefs));

    await tester.tap(find.text('run'));
    await tester.pumpAndSettle();
    expect(find.text('How updates work'), findsNothing);
    expect(prefs.getBool(sideloadUpdateNoticeSeenKey), isNull);
  });
}
