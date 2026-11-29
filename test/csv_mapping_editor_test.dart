import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/features/import/csv_mapping_editor.dart';
import 'package:arabinda_money/features/import/csv_mapping_presets.dart';

CsvMappingPreset? lastSaved;
CsvMappingPreset? lastReturned;
CsvMappingPreset? lastDeleted;

Widget _host({
  required List<String> columns,
  CsvMappingPreset? initial,
  bool allowDelete = false,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async {
              lastReturned = await showCsvMappingEditor(
                context,
                columns: columns,
                initial: initial,
                onSave: (preset) async => lastSaved = preset,
                onDelete: allowDelete
                    ? (preset) async => lastDeleted = preset
                    : null,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

CsvMappingPreset _customPreset() => const CsvMappingPreset(
      name: 'My bank',
      key: 'custom_1',
      dateColumn: 0,
      typeColumn: 1,
      amountColumn: 2,
      accountColumn: 3,
      dateFormat: 'dd/MM/yyyy',
      hasHeader: false,
      createdAt: 1000,
    );

void main() {
  setUp(() {
    lastSaved = null;
    lastReturned = null;
    lastDeleted = null;
  });

  void useTallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('maps columns and returns the saved preset', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(_host(
      columns: const ['Date', 'Narration', 'Withdrawal', 'Account'],
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Column mapping'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('csv_preset_name')),
      'My bank CSV',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('csv_preset_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('csv_preset_save')));
    await tester.pumpAndSettle();

    expect(lastSaved, isNotNull);
    expect(lastSaved!.name, 'My bank CSV');
    expect(lastSaved!.key, startsWith('custom_'));
    expect(lastSaved!.dateColumn, 0);
    expect(lastSaved!.typeColumn, 1);
    expect(lastSaved!.amountColumn, 2);
    expect(lastSaved!.accountColumn, 3);
    expect(lastSaved!.dateFormat, 'yyyy-MM-dd');
    expect(lastSaved!.hasHeader, isTrue);
    expect(lastSaved!.builtIn, isFalse);
    expect(lastReturned, same(lastSaved));
  });

  testWidgets('keeps save disabled without a name or enough columns',
      (tester) async {
    useTallView(tester);
    await tester.pumpWidget(_host(columns: const ['Date', 'Amount']));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('csv_preset_too_few_columns')),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('csv_preset_save')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('deletes a custom preset after confirmation', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(_host(
      columns: const ['Date', 'Type', 'Amount', 'Account'],
      initial: _customPreset(),
      allowDelete: true,
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Save changes'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('csv_preset_delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('csv_preset_delete')));
    await tester.pumpAndSettle();

    expect(find.text('Delete preset?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('csv_preset_delete_confirm')));
    await tester.pumpAndSettle();

    expect(lastDeleted, isNotNull);
    expect(lastDeleted!.key, 'custom_1');
    expect(lastReturned, isNull);
  });
}
