import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';
import 'package:arabinda_money/features/sms_capture/sms_capture_providers.dart';
import 'package:arabinda_money/features/sms_capture/sms_parser.dart';
import 'package:arabinda_money/features/sms_capture/sms_pending_store.dart';
import 'package:arabinda_money/features/sms_capture/sms_reader.dart';

class _FakeReader extends SmsReader {
  List<SmsMessage> messages;
  List<SmsMessage> pendingMessages;
  bool supported;
  bool permission;
  bool receivePermission;
  int reads = 0;
  int drains = 0;

  _FakeReader({
    this.messages = const [],
    this.pendingMessages = const [],
    this.supported = true,
    this.permission = true,
    this.receivePermission = true,
  });

  @override
  bool get isSupported => supported;

  @override
  Future<bool> hasPermission() async => permission;

  @override
  Future<bool> hasReceivePermission() async => receivePermission;

  @override
  Future<List<SmsMessage>> readMessages({int days = 30}) async {
    reads++;
    return messages;
  }

  @override
  Future<List<SmsMessage>> drainPending() async {
    drains++;
    final drained = pendingMessages;
    pendingMessages = const [];
    return drained;
  }
}

SmsMessage _debit(String id) => SmsMessage(
      id: id,
      sender: 'AD-HDFCBK',
      body: 'Rs.500.00 debited from A/c XX1234 to VPA swiggy@ybl',
      receivedAt: DateTime(2026, 11, 12, 10, 30),
    );

SmsCandidate _draft(String id) => SmsCandidate(
      messageId: id,
      sender: 'AD-HDFCBK',
      rawBody: 'Rs.500.00 debited',
      amountMinor: 50000,
      kind: TxKind.expense,
      merchant: 'swiggy@ybl',
      receivedAt: DateTime(2026, 11, 12, 10, 30),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(ProviderContainer, SharedPreferences)> container(
    _FakeReader reader, {
    Map<String, Object> values = const {},
  }) async {
    SharedPreferences.setMockInitialValues(values);
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        smsReaderProvider.overrideWithValue(reader),
      ],
    );
    addTearDown(c.dispose);
    return (c, prefs);
  }

  test('unsupported platforms report no drafts and never read', () async {
    final reader = _FakeReader(supported: false);
    final (c, _) = await container(reader);

    expect(await c.read(smsAutoScanProvider.future), 0);
    expect(reader.reads, 0);
  });

  test('without permission the badge stays empty', () async {
    final reader = _FakeReader(permission: false);
    final (c, prefs) = await container(
      reader,
      values: {'sms_auto_scan': true},
    );
    await SmsPendingStore(prefs).write([_draft('1')]);

    expect(await c.read(smsAutoScanProvider.future), 0);
    expect(reader.reads, 0);
  });

  test('disabled auto-scan still counts unreviewed drafts', () async {
    final reader = _FakeReader(messages: [_debit('2')]);
    final (c, prefs) = await container(reader);
    await SmsPendingStore(prefs).write([_draft('1')]);

    expect(await c.read(smsAutoScanProvider.future), 1);
    expect(reader.reads, 0);
  });

  test('enabled auto-scan reads once and caches the drafts', () async {
    final reader = _FakeReader(messages: [_debit('1')]);
    final (c, prefs) = await container(
      reader,
      values: {'sms_auto_scan': true},
    );

    expect(await c.read(smsAutoScanProvider.future), 1);
    expect(reader.reads, 1);
    expect(SmsPendingStore(prefs).read().single.messageId, '1');
  });

  group('background capture provider', () {
    test('disabled capture never drains the native queue', () async {
      final reader = _FakeReader(pendingMessages: [_debit('1')]);
      final (c, _) = await container(reader);

      expect(await c.read(smsBackgroundCaptureProvider.future), 0);
      expect(reader.drains, 0);
    });

    test('without RECEIVE_SMS permission nothing is drained', () async {
      final reader = _FakeReader(
        pendingMessages: [_debit('1')],
        receivePermission: false,
      );
      final (c, _) = await container(
        reader,
        values: {'sms_background_capture': true},
      );

      expect(await c.read(smsBackgroundCaptureProvider.future), 0);
      expect(reader.drains, 0);
    });

    test('enabled capture drains once and caches the drafts', () async {
      final reader = _FakeReader(pendingMessages: [_debit('1')]);
      final (c, prefs) = await container(
        reader,
        values: {'sms_background_capture': true},
      );

      expect(await c.read(smsBackgroundCaptureProvider.future), 1);
      expect(reader.drains, 1);
      expect(SmsPendingStore(prefs).read().single.messageId, '1');
    });

    test('disabled capture still surfaces existing unreviewed drafts', () async {
      final reader = _FakeReader(pendingMessages: [_debit('2')]);
      final (c, prefs) = await container(reader);
      await SmsPendingStore(prefs).write([_draft('1')]);

      expect(await c.read(smsBackgroundCaptureProvider.future), 1);
      expect(reader.drains, 0);
    });
  });
}
