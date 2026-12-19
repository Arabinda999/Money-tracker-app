import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/data/providers.dart';
import 'package:dhan_diary/features/doc_import/doc_models.dart';
import 'package:dhan_diary/features/doc_import/doc_review_screen.dart';

/// Synthetic result shaped like a real welcome letter, but with made-up values
/// (never a real borrower, account or lender document).
ExtractionResult _result({
  bool includePrincipal = true,
  bool tenureDerived = true,
}) {
  const snippet = SourceSnippet(
    text: 'Loan Amount (Rs.) 4,10,699.00',
    line: 1,
    pageNumber: 2,
  );
  final fields = <String, ExtractedValue>{
    DocFields.lender: const ExtractedValue(
      display: 'Poonawalla Fincorp',
      confidence: 0.95,
      snippet: SourceSnippet(
        text: 'Greetings from Poonawalla Fincorp Ltd',
        line: 1,
        pageNumber: 1,
      ),
    ),
    DocFields.annualRate: const ExtractedValue(
      display: '17.68%',
      confidence: 0.9,
      snippet: SourceSnippet(
        text: 'Annualized Rate of Interest (%) 17.68 % p.a.',
        line: 1,
        pageNumber: 2,
      ),
    ),
    DocFields.emi: const ExtractedValue(
      display: '₹11,996.00',
      confidence: 0.94,
      snippet: SourceSnippet(
        text: 'EMI Amount (Rs.) 11,996.00',
        line: 1,
        pageNumber: 2,
      ),
    ),
    DocFields.tenure: ExtractedValue(
      display: '48',
      confidence: tenureDerived ? 0.6 : 0.9,
      derived: tenureDerived,
      snippet: tenureDerived
          ? null
          : const SourceSnippet(
              text: 'Tenor 48 Months',
              line: 1,
              pageNumber: 2,
            ),
    ),
    DocFields.dueDay: const ExtractedValue(
      display: '5',
      confidence: 0.88,
      snippet: SourceSnippet(
        text: 'EMI Cycle Date 5 of every month',
        line: 1,
        pageNumber: 2,
      ),
    ),
  };
  if (includePrincipal) {
    fields[DocFields.principal] = const ExtractedValue(
      display: '₹4,10,699.00',
      confidence: 0.82,
      snippet: snippet,
    );
  }
  return ExtractionResult(
    kind: DocKind.loanSanction,
    rawText: 'synthetic',
    fields: fields,
    warnings: const ['Tenure was derived from the loan amount, rate and EMI.'],
  );
}

Widget _app({
  required ExtractionResult result,
  required void Function(ReviewOutcome?) onOutcome,
  required SharedPreferences prefs,
  double textScale = 1,
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [prefsProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      theme: theme ?? AppTheme.light(const Color(0xFF5B63F3)),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                final outcome = await DocumentReviewScreen.show(
                  context,
                  result: result,
                );
                onOutcome(outcome);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    200,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 80,
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('actions stay pinned at 360 dp with 200% text', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    ReviewOutcome? outcome;
    await tester.pumpWidget(
      _app(
        result: _result(),
        prefs: await SharedPreferences.getInstance(),
        textScale: 2,
        onOutcome: (value) => outcome = value,
      ),
    );
    await _open(tester);

    expect(find.text('Review loan fields'), findsOneWidget);
    expect(
      find.byKey(const Key('review-create')).hitTestable(),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('review-edit-in-form')).hitTestable(),
      findsOneWidget,
    );
    expect(
      find.text('Found 6 of 19 fields - 2 need your check'),
      findsOneWidget,
    );

    // Everything else is reachable by scrolling, including the last field.
    expect(find.text('Borrower').hitTestable(), findsNothing);
    await _scrollTo(tester, find.text('Borrower'));
    expect(find.text('Borrower').hitTestable(), findsOneWidget);

    // The action bar is still on screen after scrolling to the very bottom.
    expect(
      find.byKey(const Key('review-create')).hitTestable(),
      findsOneWidget,
    );
    expect(outcome, isNull);
  });

  testWidgets('dragging the sheet body scrolls instead of dismissing it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    ReviewOutcome? outcome;
    await tester.pumpWidget(
      _app(
        result: _result(),
        prefs: await SharedPreferences.getInstance(),
        onOutcome: (value) => outcome = value,
      ),
    );
    await _open(tester);

    await tester.drag(find.text('Review loan fields'), const Offset(0, 400));
    await tester.pumpAndSettle();

    expect(find.text('Review loan fields'), findsOneWidget);
    expect(outcome, isNull);
  });

  testWidgets('missing fields are listed with an Add affordance', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        result: _result(includePrincipal: false),
        prefs: await SharedPreferences.getInstance(),
        onOutcome: (_) {},
      ),
    );
    await _open(tester);

    expect(find.text('Not found'), findsWidgets);
    expect(find.textContaining('Tap Add to enter'), findsWidgets);
    expect(
      find.text('Found 5 of 19 fields - 1 needs your check'),
      findsOneWidget,
    );
  });

  testWidgets('derived values need one extra confirmation tap', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    ReviewOutcome? outcome;
    await tester.pumpWidget(
      _app(
        result: _result(),
        prefs: await SharedPreferences.getInstance(),
        onOutcome: (value) => outcome = value,
      ),
    );
    await _open(tester);

    expect(
      find.text('Calculated from the other fields — please verify.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('review-create')));
    await tester.pumpAndSettle();
    expect(find.text('Check the derived values'), findsOneWidget);

    await tester.tap(find.text('They look right'));
    await tester.pumpAndSettle();

    expect(outcome, isNotNull);
    expect(outcome!.verifiedDerived, contains(DocFields.tenure));
    expect(outcome!.loan!.principalMinor, 41069900);
    expect(outcome!.loan!.firstEmiDate, isNull);
  });

  testWidgets('Create loan refuses to continue with a missing required field', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    ReviewOutcome? outcome;
    await tester.pumpWidget(
      _app(
        result: _result(includePrincipal: false),
        prefs: await SharedPreferences.getInstance(),
        onOutcome: (value) => outcome = value,
      ),
    );
    await _open(tester);

    await tester.tap(find.byKey(const Key('review-create')));
    await tester.pumpAndSettle();

    expect(find.text('Add loan amount to create the loan.'), findsOneWidget);
    expect(outcome, isNull);
    expect(find.text('Review loan fields'), findsOneWidget);
  });

  testWidgets('editing a field is kept and closing asks before discarding', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    ReviewOutcome? outcome;
    await tester.pumpWidget(
      _app(
        result: _result(),
        prefs: await SharedPreferences.getInstance(),
        onOutcome: (value) => outcome = value,
      ),
    );
    await _open(tester);

    await _scrollTo(tester, find.text('Loan amount'));
    await tester.tap(find.text('Loan amount'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '450000');
    await tester.pumpAndSettle();
    expect(find.textContaining('Will save'), findsOneWidget);
    await tester.tap(find.byKey(const Key('field-editor-save')));
    await tester.pumpAndSettle();

    expect(find.text('₹4,50,000'), findsOneWidget);

    await tester.tap(find.byTooltip('Close review'));
    await tester.pumpAndSettle();
    expect(find.text('Discard scan?'), findsOneWidget);

    await tester.tap(find.text('Keep reviewing'));
    await tester.pumpAndSettle();
    expect(find.text('Review loan fields'), findsOneWidget);

    await tester.tap(find.byTooltip('Close review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard scan'));
    await tester.pumpAndSettle();

    expect(outcome, isNull);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('sheet uses the surface token, not the success colour', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final theme = AppTheme.light(const Color(0xFF5B63F3));
    await tester.pumpWidget(
      _app(
        result: _result(),
        prefs: await SharedPreferences.getInstance(),
        theme: theme,
        onOutcome: (_) {},
      ),
    );
    await _open(tester);

    final sheetMaterial = tester.widget<Material>(
      find
          .ancestor(
            of: find.text('Review loan fields'),
            matching: find.byType(Material),
          )
          .last,
    );
    expect(sheetMaterial.color, theme.colorScheme.surface);
    expect(sheetMaterial.color, isNot(AppPalette.light.success));
  });

  testWidgets('asset review keeps its own labels and primary action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    const result = ExtractionResult(
      kind: DocKind.fixedDeposit,
      rawText: 'synthetic',
      fields: {
        DocFields.assetName: ExtractedValue(
          display: 'Test FD',
          confidence: 0.9,
        ),
        DocFields.invested: ExtractedValue(
          display: '₹1,00,000.00',
          confidence: 0.9,
        ),
      },
    );

    await tester.pumpWidget(
      _app(
        result: result,
        prefs: await SharedPreferences.getInstance(),
        onOutcome: (_) {},
      ),
    );
    await _open(tester);

    expect(find.text('Review asset fields'), findsOneWidget);
    expect(find.text('Create asset'), findsOneWidget);
    expect(find.byKey(const Key('review-edit-in-form')), findsNothing);
  });
}
