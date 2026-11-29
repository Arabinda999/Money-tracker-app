import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/sms_capture/sms_parser.dart';
import 'package:arabinda_money/features/sms_capture/sms_pending_store.dart';

SmsCandidate _candidate(
  String id, {
  DateTime? at,
  int amountMinor = 50000,
  String? merchant = 'swiggy@ybl',
}) {
  return SmsCandidate(
    messageId: id,
    sender: 'AD-HDFCBK',
    rawBody: 'Rs.500.00 debited from A/c XX1234 to VPA swiggy@ybl',
    amountMinor: amountMinor,
    kind: TxKind.expense,
    merchant: merchant,
    receivedAt: at ?? DateTime(2026, 11, 12, 10, 30),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late SmsPendingStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    store = SmsPendingStore(prefs);
  });

  test('starts empty', () {
    expect(store.read(), isEmpty);
    expect(store.count, 0);
    expect(store.lastAutoScanAt, isNull);
  });

  test('write/read round-trips every candidate field', () async {
    await store.write([_candidate('1', amountMinor: 123456)]);

    final restored = store.read().single;
    expect(restored.messageId, '1');
    expect(restored.sender, 'AD-HDFCBK');
    expect(restored.rawBody, contains('debited'));
    expect(restored.amountMinor, 123456);
    expect(restored.kind, TxKind.expense);
    expect(restored.merchant, 'swiggy@ybl');
    expect(restored.receivedAt, DateTime(2026, 11, 12, 10, 30));
  });

  test('a new store instance sees previously saved drafts', () async {
    await store.write([_candidate('9')]);

    expect(SmsPendingStore(prefs).read().single.messageId, '9');
  });

  test('read is newest first', () async {
    await store.write([
      _candidate('old', at: DateTime(2026, 11, 1)),
      _candidate('new', at: DateTime(2026, 11, 20)),
      _candidate('mid', at: DateTime(2026, 11, 10)),
    ]);

    expect(store.read().map((c) => c.messageId), ['new', 'mid', 'old']);
  });

  test('write de-duplicates by message id and keeps the newest parse',
      () async {
    await store.write([
      _candidate('1', amountMinor: 100),
      _candidate('1', amountMinor: 200),
    ]);

    final rows = store.read();
    expect(rows, hasLength(1));
    expect(rows.single.amountMinor, 200);
  });

  test('merge keeps older drafts and adds new ones', () async {
    await store.write([_candidate('1', at: DateTime(2026, 10, 1))]);
    await store.merge([_candidate('2', at: DateTime(2026, 11, 2))]);

    expect(store.read().map((c) => c.messageId), ['2', '1']);
  });

  test('remove drops only the requested draft', () async {
    await store.write([_candidate('1'), _candidate('2')]);
    await store.remove('1');

    expect(store.read().map((c) => c.messageId), ['2']);
  });

  test('removeAll drops several drafts at once', () async {
    await store.write([_candidate('1'), _candidate('2'), _candidate('3')]);
    await store.removeAll(['1', '3']);

    expect(store.read().map((c) => c.messageId), ['2']);
  });

  test('the queue is capped, dropping the oldest drafts', () async {
    await store.write([
      for (var i = 0; i < SmsPendingStore.maxCandidates + 5; i++)
        _candidate('$i', at: DateTime(2026, 1, 1).add(Duration(minutes: i))),
    ]);

    final rows = store.read();
    expect(rows, hasLength(SmsPendingStore.maxCandidates));
    expect(rows.any((c) => c.messageId == '0'), isFalse);
    expect(
      rows.any((c) => c.messageId == '${SmsPendingStore.maxCandidates + 4}'),
      isTrue,
    );
  });

  test('corrupt JSON falls back to an empty queue', () async {
    await prefs.setString('sms_pending_candidates_v1', '{definitely not json');

    expect(store.read(), isEmpty);
  });

  test('malformed rows are skipped without losing valid ones', () async {
    final valid = _candidate('ok');
    await prefs.setString(
      'sms_pending_candidates_v1',
      jsonEncode([
        {'id': 'missing-everything'},
        {'id': 'bad-kind', 'body': 'x', 'amount': 1, 'kind': 'nope', 'at': 1},
        valid.toJson(),
      ]),
    );

    final rows = store.read();
    expect(rows, hasLength(1));
    expect(rows.single.messageId, 'ok');
  });

  test('clearing empties the queue', () async {
    await store.write([_candidate('1')]);
    await store.clear();

    expect(store.read(), isEmpty);
    expect(prefs.containsKey('sms_pending_candidates_v1'), isFalse);
  });

  test('auto-scan timestamp round-trips and clears', () async {
    final at = DateTime(2026, 11, 12, 9);
    await store.markAutoScanAt(at);

    expect(store.lastAutoScanAt, at);

    await store.clearAutoScanStamp();
    expect(store.lastAutoScanAt, isNull);
  });
}
