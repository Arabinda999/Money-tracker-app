import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/features/sms_capture/sms_processed_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late SmsProcessedStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    store = SmsProcessedStore(prefs);
  });

  test('starts empty', () {
    expect(store.ids(), isEmpty);
    expect(store.contains('1'), isFalse);
  });

  test('markProcessed persists an id', () async {
    await store.markProcessed('abc');

    expect(store.contains('abc'), isTrue);
    expect(prefs.getStringList('sms_processed_ids_v1'), ['abc']);
  });

  test('marking the same id twice is idempotent', () async {
    await store.markProcessed('abc');
    await store.markProcessed('abc');

    expect(store.ids(), {'abc'});
    expect(prefs.getStringList('sms_processed_ids_v1'), ['abc']);
  });

  test('markAll skips blanks and duplicates', () async {
    await store.markAll(['1', '', '2', '1']);

    expect(store.ids(), {'1', '2'});
  });

  test('a new store instance sees previously saved ids', () async {
    await store.markProcessed('99');

    final reopened = SmsProcessedStore(prefs);
    expect(reopened.contains('99'), isTrue);
  });

  test('clear removes everything', () async {
    await store.markAll(['1', '2']);
    await store.clear();

    expect(store.ids(), isEmpty);
    expect(prefs.containsKey('sms_processed_ids_v1'), isFalse);
  });

  test('the list is capped', () async {
    await store.markAll([for (var i = 0; i < 2005; i++) '$i']);

    final ids = prefs.getStringList('sms_processed_ids_v1')!;
    expect(ids.length, 2000);
    // Oldest entries are dropped first.
    expect(ids.contains('0'), isFalse);
    expect(ids.contains('2004'), isTrue);
  });
}
