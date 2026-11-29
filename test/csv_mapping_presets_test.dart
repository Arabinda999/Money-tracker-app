import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/features/import/csv_mapping_presets.dart';

CsvMappingPreset _custom({
  String name = 'My bank',
  String key = 'custom_1',
  int createdAt = 1000,
}) =>
    CsvMappingPreset(
      name: name,
      key: key,
      dateColumn: 2,
      typeColumn: 0,
      amountColumn: 1,
      accountColumn: 3,
      noteColumn: 4,
      dateFormat: 'dd/MM/yyyy',
      hasHeader: false,
      createdAt: createdAt,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<CsvMappingPresetStore> store() async =>
      CsvMappingPresetStore(await SharedPreferences.getInstance());

  test('starts with the built-in presets and no custom ones', () async {
    final s = await store();
    final presets = s.read();
    expect(presets.length, CsvMappingPresetStore.builtInPresets.length);
    expect(presets.every((p) => p.builtIn), isTrue);
    expect(s.getByKey('app_standard'), isNotNull);
  });

  test('saves a custom preset ahead of the built-ins', () async {
    final s = await store();
    await s.save(_custom());

    final presets = s.read();
    expect(presets.first.key, 'custom_1');
    expect(presets.first.builtIn, isFalse);
    expect(presets.first.dateColumn, 2);
    expect(presets.first.hasHeader, isFalse);
    expect(presets.length, CsvMappingPresetStore.builtInPresets.length + 1);
  });

  test('saving the same key updates instead of duplicating', () async {
    final s = await store();
    await s.save(_custom());
    await s.save(_custom(name: 'Renamed'));

    final custom = s.read().where((p) => !p.builtIn).toList();
    expect(custom, hasLength(1));
    expect(custom.single.name, 'Renamed');
  });

  test('deletes a custom preset and keeps the built-ins', () async {
    final s = await store();
    await s.save(_custom());
    await s.delete('custom_1');

    expect(s.getByKey('custom_1'), isNull);
    expect(s.getByKey('app_standard'), isNotNull);
    expect(s.read().every((p) => p.builtIn), isTrue);
  });

  test('built-in presets cannot be overwritten or deleted', () async {
    final s = await store();
    final builtIn = s.getByKey('app_standard')!;

    await s.save(CsvMappingPreset(
      name: 'Hijacked',
      key: builtIn.key,
      dateColumn: 9,
      typeColumn: 9,
      amountColumn: 9,
      accountColumn: 9,
      dateFormat: 'yyyy-MM-dd',
      createdAt: 1,
    ));
    await s.delete(builtIn.key);

    expect(s.getByKey('app_standard')!.name, builtIn.name);
  });

  test('ignores corrupt stored JSON', () async {
    SharedPreferences.setMockInitialValues({
      'csv_mapping_presets_v1': 'not-json',
    });
    final s = await store();
    expect(s.read().every((p) => p.builtIn), isTrue);
  });

  test('custom presets are ordered newest first', () async {
    final s = await store();
    await s.save(_custom(name: 'Older', key: 'older', createdAt: 100));
    await s.save(_custom(name: 'Newer', key: 'newer', createdAt: 200));

    final custom = s.read().where((p) => !p.builtIn).toList();
    expect(custom.map((p) => p.key), ['newer', 'older']);
  });
}
