import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/sms_capture/sms_parser.dart';
import 'package:arabinda_money/features/sms_capture/sms_pending_store.dart';
import 'package:arabinda_money/features/sms_capture/sms_processed_store.dart';
import 'package:arabinda_money/features/sms_capture/sms_reader.dart';
import 'package:arabinda_money/features/sms_capture/sms_scan_service.dart';

class _FakeReader extends SmsReader {
  List<SmsMessage> messages = const [];
  List<SmsMessage> pendingMessages = const [];
  bool supported = true;
  bool permission = true;
  bool receivePermission = true;
  Object? error;
  int reads = 0;
  int drains = 0;

  @override
  bool get isSupported => supported;

  @override
  Future<bool> hasPermission() async => permission;

  @override
  Future<bool> hasReceivePermission() async => receivePermission;

  @override
  Future<List<SmsMessage>> readMessages({int days = 30}) async {
    reads++;
    final failure = error;
    if (failure != null) throw failure;
    return messages;
  }

  @override
  Future<List<SmsMessage>> drainPending() async {
    drains++;
    final failure = error;
    if (failure != null) throw failure;
    final drained = pendingMessages;
    pendingMessages = const [];
    return drained;
  }
}

SmsMessage _debit(String id, {DateTime? at}) => SmsMessage(
      id: id,
      sender: 'AD-HDFCBK',
      body: 'Rs.500.00 debited from A/c XX1234 on 12-11-26 to VPA '
          'swiggy@ybl (UPI Ref No 123). Avl Bal Rs.5000.00',
      receivedAt: at ?? DateTime(2026, 11, 12, 10, 30),
    );

SmsMessage _credit(String id, {DateTime? at}) => SmsMessage(
      id: id,
      sender: 'AD-HDFCBK',
      body: 'Rs.5,000.00 credited to A/c XX1234 on 12-11-26 Info: SALARY',
      receivedAt: at ?? DateTime(2026, 11, 12, 11),
    );

SmsMessage _otp(String id) => SmsMessage(
      id: id,
      sender: 'AD-HDFCBK',
      body: '123456 is your OTP for a transaction of Rs.500. '
          'Do not share it with anyone.',
      receivedAt: DateTime(2026, 11, 12, 10, 45),
    );

SmsCandidate _draft(String id, {DateTime? at}) => SmsCandidate(
      messageId: id,
      sender: 'AD-HDFCBK',
      rawBody: 'Rs.500.00 debited',
      amountMinor: 50000,
      kind: TxKind.expense,
      merchant: 'swiggy@ybl',
      receivedAt: at ?? DateTime(2026, 11, 12, 10, 30),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late SmsProcessedStore processed;
  late SmsPendingStore pending;
  late _FakeReader reader;
  late SmsScanService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    processed = SmsProcessedStore(prefs);
    pending = SmsPendingStore(prefs);
    reader = _FakeReader();
    service = SmsScanService(
      reader: reader,
      processed: processed,
      pending: pending,
    );
  });

  group('scan', () {
    test('parses payments, ignores OTPs and duplicate ids', () async {
      reader.messages = [
        _debit('1', at: DateTime(2026, 11, 12, 10, 30)),
        _otp('2'),
        _debit('1', at: DateTime(2026, 11, 12, 10, 30)),
        _credit('3', at: DateTime(2026, 11, 12, 11)),
      ];

      final found = await service.scan();

      expect(found.map((c) => c.messageId), ['3', '1']);
      expect(found.last.kind, TxKind.expense);
      expect(found.first.kind, TxKind.income);
    });

    test('skips messages the user already handled', () async {
      await processed.markProcessed('1');
      reader.messages = [_debit('1'), _debit('2')];

      final found = await service.scan();

      expect(found.map((c) => c.messageId), ['2']);
    });

    test('scan does not persist by itself', () async {
      reader.messages = [_debit('1')];

      await service.scan();

      expect(pending.read(), isEmpty);
    });
  });

  group('loadPending', () {
    test('returns cached drafts newest first', () async {
      await pending.write([
        _draft('old', at: DateTime(2026, 11, 1)),
        _draft('new', at: DateTime(2026, 11, 9)),
      ]);

      final rows = await service.loadPending();

      expect(rows.map((c) => c.messageId), ['new', 'old']);
    });

    test('drops drafts that were handled elsewhere', () async {
      await pending.write([_draft('1'), _draft('2')]);
      await processed.markProcessed('1');

      final rows = await service.loadPending();

      expect(rows.map((c) => c.messageId), ['2']);
      expect(pending.count, 1);
    });
  });

  group('autoScan', () {
    test('caches parsed drafts so they survive until review', () async {
      reader.messages = [_debit('1'), _credit('2')];

      final rows = await service.autoScan();

      expect(reader.reads, 1);
      expect(rows, hasLength(2));
      expect(pending.count, 2);
      expect(pending.lastAutoScanAt, isNotNull);
    });

    test('respects the cooldown before reading the inbox again', () async {
      final t0 = DateTime(2026, 11, 12, 10);
      reader.messages = [_debit('1')];
      await service.autoScan(now: t0);

      reader.messages = [_debit('1'), _debit('4')];
      final withinCooldown = await service.autoScan(
        now: t0.add(const Duration(minutes: 5)),
      );

      expect(reader.reads, 1);
      expect(withinCooldown.map((c) => c.messageId), ['1']);

      final afterCooldown = await service.autoScan(
        now: t0.add(const Duration(minutes: 16)),
      );

      expect(reader.reads, 2);
      expect(afterCooldown.map((c) => c.messageId), contains('4'));
    });

    test('never reads without permission and keeps cached drafts', () async {
      reader.permission = false;
      await pending.write([_draft('1')]);

      final rows = await service.autoScan();

      expect(reader.reads, 0);
      expect(rows.map((c) => c.messageId), ['1']);
    });

    test('no-ops on unsupported platforms', () async {
      reader.supported = false;

      final rows = await service.autoScan();

      expect(reader.reads, 0);
      expect(rows, isEmpty);
    });

    test('a read failure keeps existing drafts instead of throwing', () async {
      await pending.write([_draft('1')]);
      reader.error = const SmsReadException('permission_denied', 'nope');

      final rows = await service.autoScan();

      expect(rows.map((c) => c.messageId), ['1']);
    });

    test('merging a fresh window keeps drafts from an older scan', () async {
      await pending.write([_draft('old-30d')]);
      reader.messages = [_debit('new-7d')];

      final rows = await service.autoScan();

      expect(rows.map((c) => c.messageId), containsAll(['old-30d', 'new-7d']));
    });
  });

  group('drainIncoming', () {
    test('parses drained background messages and caches drafts', () async {
      reader.pendingMessages = [_debit('bg-1'), _credit('bg-2')];

      final rows = await service.drainIncoming();

      expect(reader.drains, 1);
      expect(rows.map((c) => c.messageId), containsAll(['bg-1', 'bg-2']));
      expect(pending.count, 2);
    });

    test('ignores OTPs and duplicate ids from the native queue', () async {
      reader.pendingMessages = [
        _debit('bg-1'),
        _otp('bg-otp'),
        _debit('bg-1'),
      ];

      final rows = await service.drainIncoming();

      expect(rows.map((c) => c.messageId), ['bg-1']);
    });

    test('skips messages the user already handled', () async {
      await processed.markProcessed('bg-1');
      reader.pendingMessages = [_debit('bg-1'), _debit('bg-2')];

      final rows = await service.drainIncoming();

      expect(rows.map((c) => c.messageId), ['bg-2']);
    });

    test('merges background drafts with existing pending drafts', () async {
      await pending.write([_draft('old')]);
      reader.pendingMessages = [_debit('bg-new')];

      final rows = await service.drainIncoming();

      expect(rows.map((c) => c.messageId), containsAll(['old', 'bg-new']));
    });

    test('never drains without RECEIVE_SMS permission', () async {
      reader.receivePermission = false;
      reader.pendingMessages = [_debit('bg-1')];

      final rows = await service.drainIncoming();

      expect(reader.drains, 0);
      expect(rows, isEmpty);
    });

    test('no-ops on unsupported platforms', () async {
      reader.supported = false;
      reader.pendingMessages = [_debit('bg-1')];

      final rows = await service.drainIncoming();

      expect(reader.drains, 0);
      expect(rows, isEmpty);
    });

    test('an empty queue keeps existing drafts unchanged', () async {
      await pending.write([_draft('old')]);

      final rows = await service.drainIncoming();

      expect(rows.map((c) => c.messageId), ['old']);
    });

    test('does not insert transactions — only queues drafts', () async {
      reader.pendingMessages = [_debit('bg-1')];

      await service.drainIncoming();

      // The draft is cached for review; it is not marked handled/processed.
      expect(processed.contains('bg-1'), isFalse);
      expect(pending.read().map((c) => c.messageId), ['bg-1']);
    });
  });

  group('mutations', () {
    test('markHandled marks the id and drops the draft', () async {
      await pending.write([_draft('1'), _draft('2')]);

      await service.markHandled('1');

      expect(processed.contains('1'), isTrue);
      expect(pending.read().map((c) => c.messageId), ['2']);
    });

    test('saveDrafts replaces the queue and stamps the read time', () async {
      await pending.write([_draft('stale')]);

      await service.saveDrafts([
        _draft('1', at: DateTime(2026, 11, 1)),
        _draft('2', at: DateTime(2026, 11, 2)),
      ]);

      expect(pending.read().map((c) => c.messageId), ['2', '1']);
      expect(pending.lastAutoScanAt, isNotNull);
    });

    test('clearDrafts removes everything including the scan stamp', () async {
      await pending.write([_draft('1')]);
      await pending.markAutoScanAt(DateTime(2026, 11, 12));

      await service.clearDrafts();

      expect(pending.read(), isEmpty);
      expect(pending.lastAutoScanAt, isNull);
    });
  });
}
