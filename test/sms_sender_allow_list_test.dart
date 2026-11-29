import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/features/sms_capture/sms_parser.dart';
import 'package:arabinda_money/features/sms_capture/sms_reader.dart';
import 'package:arabinda_money/features/sms_capture/sms_sender_allow_list.dart';
import 'package:arabinda_money/features/sms_capture/sms_pending_store.dart';
import 'package:arabinda_money/features/sms_capture/sms_processed_store.dart';
import 'package:arabinda_money/features/sms_capture/sms_scan_service.dart';

SmsMessage _msg(
  String body, {
  String id = '1',
  String sender = 'AD-HDFCBK',
  DateTime? at,
}) {
  return SmsMessage(
    id: id,
    sender: sender,
    body: body,
    receivedAt: at ?? DateTime(2026, 11, 12, 10, 30),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SmsSenderAllowListStore', () {
    late SharedPreferences prefs;
    late SmsSenderAllowListStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      store = SmsSenderAllowListStore(prefs);
    });

    test('starts empty', () {
      expect(store.read(), isEmpty);
      expect(store.actionFor('AD-HDFCBK'), SmsSenderAction.unknown);
    });

    test('setAction persists and normalises the sender', () async {
      await store.setAction('AD-HDFCBK', SmsSenderAction.allow);

      expect(store.actionFor('AD-HDFCBK'), SmsSenderAction.allow);
      expect(store.actionFor('ad-hdfcbk'), SmsSenderAction.allow);
      expect(store.actionFor('+91-AD-HDFCBK'), SmsSenderAction.allow);
    });

    test('setAction with block rejects the sender', () async {
      await store.setAction('AD-OFFER', SmsSenderAction.block);

      expect(store.actionFor('AD-OFFER'), SmsSenderAction.block);
    });

    test('clearAction returns to unknown', () async {
      await store.setAction('AD-HDFCBK', SmsSenderAction.allow);
      await store.clearAction('AD-HDFCBK');

      expect(store.actionFor('AD-HDFCBK'), SmsSenderAction.unknown);
    });

    test('latest decision wins for the same sender', () async {
      await store.setAction('AD-HDFCBK', SmsSenderAction.block);
      await store.setAction('AD-HDFCBK', SmsSenderAction.allow);

      expect(store.actionFor('AD-HDFCBK'), SmsSenderAction.allow);
    });

    test('list is capped at maxEntries', () async {
      for (var i = 0; i < 510; i++) {
        await store.setAction('SENDER$i', SmsSenderAction.allow);
      }

      // Oldest entries should have fallen off
      expect(store.read().length, 500);
      expect(store.actionFor('SENDER0'), SmsSenderAction.unknown);
      expect(store.actionFor('SENDER509'), SmsSenderAction.allow);
    });

    test('survives store recreation', () async {
      await store.setAction('AD-HDFCBK', SmsSenderAction.allow);

      final newStore = SmsSenderAllowListStore(prefs);
      expect(newStore.actionFor('AD-HDFCBK'), SmsSenderAction.allow);
    });
  });

  group('Parser respects allow/block list', () {
    const parser = SmsTransactionParser();
    late SmsSenderAllowListStore allowList;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      allowList = SmsSenderAllowListStore(prefs);
    });

    test('block action silently rejects a valid debit', () async {
      await allowList.setAction('AD-UNKNOWN', SmsSenderAction.block);

      final c = parser.parseWithAllowList(
        _msg('Rs.500.00 debited from A/c XX1234', sender: 'AD-UNKNOWN'),
        allowList,
      );

      expect(c, isNull);
    });

    test('allow action verifies an unknown sender', () async {
      await allowList.setAction('AD-UNKNOWN', SmsSenderAction.allow);

      final c = parser.parseWithAllowList(
        _msg('Rs.500.00 debited from A/c XX1234', sender: 'AD-UNKNOWN'),
        allowList,
      );

      expect(c, isNotNull);
      expect(c!.senderVerified, isTrue);
    });

    test('unknown action falls back to classifier', () async {
      // Don't set any action for AD-UNKNOWN
      final c = parser.parseWithAllowList(
        _msg('Rs.500.00 debited from A/c XX1234', sender: 'AD-UNKNOWN'),
        allowList,
      );

      expect(c, isNotNull);
      expect(c!.senderVerified, isFalse);
    });

    test('known sender stays verified even without allow action', () {
      final c = parser.parseWithAllowList(
        _msg('Rs.500.00 debited from A/c XX1234', sender: 'AD-HDFCBK'),
        allowList,
      );

      expect(c, isNotNull);
      expect(c!.senderVerified, isTrue);
    });

    test('block overrides even a known bank sender', () async {
      await allowList.setAction('AD-HDFCBK', SmsSenderAction.block);

      final c = parser.parseWithAllowList(
        _msg('Rs.500.00 debited from A/c XX1234', sender: 'AD-HDFCBK'),
        allowList,
      );

      expect(c, isNull);
    });
  });

  group('Scan service integrates allow list', () {
    late SharedPreferences prefs;
    late _FakeReader reader;
    late SmsProcessedStore processed;
    late SmsPendingStore pending;
    late SmsSenderAllowListStore allowList;
    late SmsScanService service;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();

      reader = _FakeReader();
      processed = SmsProcessedStore(prefs);
      pending = SmsPendingStore(prefs);
      allowList = SmsSenderAllowListStore(prefs);

      service = SmsScanService(
        reader: reader,
        processed: processed,
        pending: pending,
        allowList: allowList,
      );
    });

    test('blocked sender never produces a candidate from scan()', () async {
      reader.messages = [
        _msg('Rs.500.00 debited from A/c XX1', id: '1', sender: 'AD-UNKNOWN'),
      ];
      await allowList.setAction('AD-UNKNOWN', SmsSenderAction.block);

      final candidates = await service.scan();

      expect(candidates, isEmpty);
    });

    test('allowed sender becomes verified in scan()', () async {
      reader.messages = [
        _msg('Rs.500.00 debited from A/c XX1', id: '1', sender: 'AD-UNKNOWN'),
      ];
      await allowList.setAction('AD-UNKNOWN', SmsSenderAction.allow);

      final candidates = await service.scan();

      expect(candidates.single.senderVerified, isTrue);
    });

    test('blocked sender never produces a candidate from drainIncoming()', () async {
      reader.pendingMessages = [
        _msg('Rs.500.00 debited from A/c XX1', id: 'bg-1', sender: 'AD-UNKNOWN'),
      ];
      await allowList.setAction('AD-UNKNOWN', SmsSenderAction.block);

      final candidates = await service.drainIncoming();

      expect(candidates, isEmpty);
    });

    test('allowed sender becomes verified in drainIncoming()', () async {
      reader.pendingMessages = [
        _msg('Rs.500.00 debited from A/c XX1', id: 'bg-1', sender: 'AD-UNKNOWN'),
      ];
      await allowList.setAction('AD-UNKNOWN', SmsSenderAction.allow);

      final candidates = await service.drainIncoming();

      expect(candidates.single.senderVerified, isTrue);
    });
  });
}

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