import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/formatting/money.dart';
import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/providers.dart' show prefsProvider;
import 'package:dhan_diary/data/repositories/tax_saver_service.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/bill_split/bill_split_screen.dart';
import 'package:dhan_diary/features/gst_scanner/gst_invoice_parser.dart';
import 'package:dhan_diary/features/gst_scanner/gst_ocr_service.dart';
import 'package:dhan_diary/features/gst_scanner/gst_scan_screen.dart';
import 'package:dhan_diary/features/gst_scanner/gst_scan_service.dart';
import 'package:dhan_diary/features/tax_saver/tax_saver_screen.dart';

import 'db_helper.dart';

class _FakeGstOcr extends GstOcrService {
  final String text;
  const _FakeGstOcr(this.text);

  @override
  Future<String> recognizeImage(XFile image) async => text;

  @override
  Future<String> recognizeBytes(Uint8List bytes) async => text;
}

/// Roadmap B5 phase 9: Bill Split, Tax Saver and GST invoice scanner
/// localisation in Hindi and Odia.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget localizedApp(
    String code,
    Widget home, {
    List<dynamic> overrides = const [],
  }) {
    return ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp(
        locale: Locale(code),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [
          AppStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      ),
    );
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  group('B5 phase 9 strings (bill split, tax saver, GST scanner)', () {
    test('formatted phase 9 strings fill placeholders in every language', () {
      final placeholder = RegExp(r'\{[a-zA-Z][a-zA-Z0-9]*\}');
      final en = AppStrings('en');
      final keys = AppStrings.allKeys.where(
        (k) =>
            k.startsWith('split') ||
            k.startsWith('accType') ||
            k.startsWith('tax') ||
            k.startsWith('gst'),
      );
      var formattedCount = 0;
      for (final key in keys) {
        final params = {
          for (final m in placeholder.allMatches(en.text(key)))
            m.group(0)!.substring(1, m.group(0)!.length - 1): 'X',
        };
        if (params.isEmpty) continue;
        formattedCount++;
        for (final code in ['en', 'hi', 'or']) {
          final formatted = AppStrings(code).format(key, params);
          expect(formatted, isNot(contains('{')), reason: '$code:$key');
          expect(formatted, contains('X'), reason: '$code:$key');
        }
      }
      expect(formattedCount, greaterThanOrEqualTo(11));
    });

    test('phase 9 strings are translated in Hindi and Odia', () {
      final en = AppStrings('en');
      final hi = AppStrings('hi');
      final or = AppStrings('or');
      const keys = [
        'splitEmptyTitle',
        'splitCreateFirst',
        'splitTitleLabel',
        'splitTotalLabel',
        'splitPaid',
        'splitUnpaid',
        'splitMarkPaid',
        'splitMarkUnpaid',
        'splitCreated',
        'accTypeCash',
        'accTypeBank',
        'accTypeWallet',
        'taxFyLabel',
        'taxYourDeductions',
        'taxTotalDeduction',
        'taxSection80cTitle',
        'taxSection80dTitle',
        'taxSection24bTitle',
        'taxRemainingHeadroom',
        'taxEmptyTitle',
        'taxEmptyBody',
        'taxDisclaimer',
        'gstRescan',
        'gstScanTitle',
        'gstCamera',
        'gstGallery',
        'gstFieldInvoiceNo',
        'gstFieldSupply',
        'gstFieldGrandTotal',
        'gstAddAsExpense',
        'gstNoTextFound',
        'gstOcrMobileOnly',
        'gstOcrReadFailed',
      ];
      for (final key in keys) {
        expect(hi.text(key), isNot(en.text(key)), reason: 'hi:$key');
        expect(or.text(key), isNot(en.text(key)), reason: 'or:$key');
      }
      expect(hi.text('splitPaidOfTotal'), contains('{paid}'));
      expect(hi.text('splitPaidOfTotal'), contains('{total}'));
      expect(or.text('taxSummaryOfTotal'), contains('{limit}'));
      expect(hi.format('gstOcrReadFailed', {'error': 'E'}), contains('E'));
      expect(hi.format('taxOverCap', {'section': '80D'}), contains('80D'));
    });

    test('GST scan and OCR errors follow the active language', () async {
      addTearDown(() => AppStrings.currentLanguageCode = 'en');

      AppStrings.currentLanguageCode = 'hi';
      final scan = GstScanService(
        const _FakeGstOcr('   '),
        const GstInvoiceParser(),
      );
      await expectLater(
        scan.scanImage(XFile('blank.jpg')),
        throwsA(
          predicate(
            (e) =>
                e is GstScanException &&
                e.message == AppStrings('hi').text('gstNoTextFound'),
          ),
        ),
      );

      AppStrings.currentLanguageCode = 'or';
      await expectLater(
        const GstOcrService().recognizeBytes(Uint8List(0)),
        throwsA(
          predicate(
            (e) =>
                e is GstOcrException &&
                e.message == AppStrings('or').text('gstOcrMobileOnly'),
          ),
        ),
      );
    });
  });

  group('B5 phase 9 localised screens render', () {
    testWidgets('BillSplitScreen shows Hindi empty state and sheet labels', (
      tester,
    ) async {
      addTearDown(() => AppStrings.currentLanguageCode = 'en');
      SharedPreferences.setMockInitialValues({});
      final db = createTestDb();
      addTearDown(db.close);
      final prefs = await SharedPreferences.getInstance();
      final hi = AppStrings('hi');

      await tester.pumpWidget(
        localizedApp(
          'hi',
          const BillSplitScreen(),
          overrides: [
            dbProvider.overrideWithValue(db),
            prefsProvider.overrideWithValue(prefs),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(hi.text('splitBillsTitle')), findsOneWidget);
      expect(find.text(hi.text('splitEmptyTitle')), findsOneWidget);
      expect(find.text(hi.text('splitEmptyMessage')), findsOneWidget);
      expect(find.text(hi.text('splitCreateFirst')), findsOneWidget);
      expect(find.text('No bill splits yet'), findsNothing);
      expect(find.text('Split bills'), findsNothing);

      await tester.tap(find.text(hi.text('splitCreateFirst')));
      await tester.pumpAndSettle();

      expect(find.text(hi.text('splitTitleLabel')), findsOneWidget);
      expect(find.text(hi.text('splitTitleHelper')), findsOneWidget);
      expect(find.text(hi.text('splitTotalLabel')), findsOneWidget);
      expect(find.text(hi.text('splitMembers')), findsOneWidget);
      expect(find.text(hi.text('splitShare')), findsWidgets);
      expect(find.text(hi.text('splitMismatch')), findsOneWidget);
      expect(find.text(hi.text('splitCreate')), findsOneWidget);
      expect(find.text('Title'), findsNothing);
      expect(find.text('Total amount'), findsNothing);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('TaxSaverScreen shows Hindi labels for an empty year', (
      tester,
    ) async {
      addTearDown(() => AppStrings.currentLanguageCode = 'en');
      SharedPreferences.setMockInitialValues({});
      final db = createTestDb();
      addTearDown(db.close);
      await seedBasic(db);
      final prefs = await SharedPreferences.getInstance();
      final hi = AppStrings('hi');
      final fy = TaxSaverService.currentFyStartYear(DateTime.now());

      await tester.pumpWidget(
        localizedApp(
          'hi',
          const TaxSaverScreen(),
          overrides: [
            dbProvider.overrideWithValue(db),
            prefsProvider.overrideWithValue(prefs),
          ],
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 200));

      expect(find.text(hi.text('taxSaverTitle')), findsOneWidget);
      expect(find.text(hi.text('taxTotalDeduction')), findsOneWidget);
      expect(find.text(hi.text('taxEmptyTitle')), findsOneWidget);
      expect(find.text(hi.text('taxYourDeductions')), findsOneWidget);
      expect(find.text(hi.text('taxSection80cTitle')), findsOneWidget);
      expect(
        find.text(
          hi.format('taxSummaryOfTotal', {'limit': Money.inr(37500000)}),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          hi.format('taxFyLabel', {'fy': TaxSaverService.fyLabel(fy)}),
        ),
        findsOneWidget,
      );
      expect(find.text('Tax saver'), findsNothing);
      expect(find.text('Total deduction'), findsNothing);
      expect(find.text('No tax-relevant entries yet'), findsNothing);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('TaxSaverScreen shows Odia section and contribution labels', (
      tester,
    ) async {
      addTearDown(() => AppStrings.currentLanguageCode = 'en');
      SharedPreferences.setMockInitialValues({});
      final db = createTestDb();
      addTearDown(db.close);
      await seedBasic(db);
      final accountId = await idOfAccount(db, 'HDFC');
      final fy = TaxSaverService.currentFyStartYear(DateTime.now());
      final key = '$fy-06-15';
      await addTx(
        db,
        kind: TxKind.expense,
        amountMinor: 1000000,
        accountId: accountId,
        dateKey: key,
        note: 'LIC',
        at: DateTime.parse(key),
      );
      final prefs = await SharedPreferences.getInstance();
      final or = AppStrings('or');

      await tester.pumpWidget(
        localizedApp(
          'or',
          const TaxSaverScreen(),
          overrides: [
            dbProvider.overrideWithValue(db),
            prefsProvider.overrideWithValue(prefs),
          ],
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 200));

      expect(find.text(or.text('taxSaverTitle')), findsOneWidget);
      expect(find.text(or.text('taxYourDeductions')), findsOneWidget);
      expect(find.text(or.text('taxSection80cTitle')), findsOneWidget);
      expect(find.text('LIC'), findsWidgets);
      expect(find.text(or.text('taxEmptyTitle')), findsNothing);
      expect(find.text('No tax-relevant entries yet'), findsNothing);
      expect(find.text('Investments & savings'), findsNothing);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('GstScanScreen shows Odia picker copy', (tester) async {
      addTearDown(() => AppStrings.currentLanguageCode = 'en');
      final or = AppStrings('or');

      await tester.pumpWidget(localizedApp('or', const GstScanScreen()));
      await tester.pumpAndSettle();

      expect(find.text(or.text('gstScannerTitle')), findsOneWidget);
      expect(find.text(or.text('gstScanTitle')), findsOneWidget);
      expect(find.text(or.text('gstScanIntro')), findsOneWidget);
      expect(find.text(or.text('gstCamera')), findsOneWidget);
      expect(find.text(or.text('gstGallery')), findsOneWidget);
      expect(find.text(or.text('gstInfoBanner')), findsOneWidget);
      expect(find.text('GST invoice scanner'), findsNothing);
      expect(find.text('Scan a GST invoice'), findsNothing);
      expect(find.text('Camera'), findsNothing);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });
  });
}
