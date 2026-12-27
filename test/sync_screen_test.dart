import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/prefs/settings_store.dart';
import 'package:dhan_diary/features/sync/sync_providers.dart';
import 'package:dhan_diary/features/sync/sync_screen.dart';
import 'package:dhan_diary/features/sync/sync_service.dart';

import 'db_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late Directory tempDir;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    tempDir = Directory.systemTemp.createTempSync('dhan_sync_screen_');
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<SyncService> makeService() async {
    final prefs = await SharedPreferences.getInstance();
    return SyncService(
      db: db,
      store: SettingsStore(prefs),
      secure: const FlutterSecureStorage(),
      documents: tempDir,
    );
  }

  Widget app(SyncService service, String code) {
    return ProviderScope(
      overrides: [syncServiceProvider.overrideWith((ref) async => service)],
      child: MaterialApp(
        theme: AppTheme.light(const Color(0xFF5B63F3)),
        locale: Locale(code),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [
          AppStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const SyncScreen(),
      ),
    );
  }

  testWidgets('Sync consent screen renders Hindi, not English', (tester) async {
    final service = await makeService();
    await tester.pumpWidget(app(service, 'hi'));
    await tester.pumpAndSettle();

    final hi = AppStrings('hi');
    final en = AppStrings('en');
    expect(find.text(hi.syncTitle), findsWidgets);
    expect(find.text(hi.syncEnable), findsOneWidget);
    expect(find.text(hi.syncConsentBody), findsOneWidget);
    expect(find.text(en.syncEnable), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sync consent screen renders Odia, not Hindi or English', (
    tester,
  ) async {
    final service = await makeService();
    await tester.pumpWidget(app(service, 'or'));
    await tester.pumpAndSettle();

    final or = AppStrings('or');
    final hi = AppStrings('hi');
    final en = AppStrings('en');
    expect(find.text(or.syncTitle), findsWidgets);
    expect(find.text(or.syncEnable), findsOneWidget);
    expect(find.text(or.syncConsentBody), findsOneWidget);
    expect(find.text(hi.syncEnable), findsNothing);
    expect(find.text(en.syncEnable), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('consent card offers pair-existing and opens the pair dialog', (
    tester,
  ) async {
    final service = await makeService();
    await tester.pumpWidget(app(service, 'en'));
    await tester.pumpAndSettle();

    final en = AppStrings('en');
    // The new pair entry point must be visible on the consent card.
    expect(find.text(en.syncPairButton), findsOneWidget);

    await tester.ensureVisible(find.text(en.syncPairButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.syncPairButton));
    await tester.pumpAndSettle();

    // The pair dialog renders with folder picker + secret field + submit.
    expect(find.text(en.syncPairTitle), findsOneWidget);
    expect(find.text(en.syncPairBody), findsOneWidget);
    expect(find.text(en.syncPairFolderLabel), findsOneWidget);
    expect(find.text(en.syncPairFolderHint), findsOneWidget);
    expect(find.text(en.syncPairUseRecovery), findsOneWidget);
    expect(find.text(en.syncPairUnlock), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pair dialog requires a folder before submitting', (
    tester,
  ) async {
    final service = await makeService();
    await tester.pumpWidget(app(service, 'en'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text(AppStrings('en').syncPairButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings('en').syncPairButton));
    await tester.pumpAndSettle();

    // Enter a passphrase but no folder, then submit -> folder-required error.
    await tester.enterText(find.byType(TextField).last, 'a-secret-passphrase');
    await tester.tap(find.text(AppStrings('en').syncPairUnlock));
    await tester.pumpAndSettle();

    expect(
      find.text(AppStrings('en').syncPairFolderRequired),
      findsOneWidget,
    );
    // Dialog stays open for the user to pick a folder.
    expect(find.text(AppStrings('en').syncPairTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
