import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';
import 'package:arabinda_money/features/sms_capture/sms_capture_providers.dart';
import 'package:arabinda_money/features/sms_capture/sms_capture_screen.dart';
import 'package:arabinda_money/features/sms_capture/sms_parser.dart';
import 'package:arabinda_money/features/sms_capture/sms_pending_store.dart';
import 'package:arabinda_money/features/sms_capture/sms_reader.dart';

import 'db_helper.dart';

class _FakeSmsReader extends SmsReader {
  List<SmsMessage> messages;
  final bool supported;
  bool permission;
  Object? error;
  int permissionRequests = 0;

  _FakeSmsReader({
    required this.messages,
    this.supported = true,
    this.permission = true,
    this.error,
  });

  @override
  bool get isSupported => supported;

  @override
  Future<bool> hasPermission() async => permission;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    permission = true;
    return permission;
  }

  @override
  Future<List<SmsMessage>> readMessages({int days = 30}) async {
    final failure = error;
    if (failure != null) throw failure;
    return messages;
  }
}

SmsMessage _debit({String id = '10'}) => SmsMessage(
      id: id,
      sender: 'AD-HDFCBK',
      body: 'Rs.500.00 debited from A/c XX1234 on 12-11-26 to VPA '
          'swiggy@ybl (UPI Ref No 123). Avl Bal Rs.5000.00',
      receivedAt: DateTime(2026, 11, 12, 10, 30),
    );

SmsCandidate _cachedDraft({String id = '55'}) => SmsCandidate(
      messageId: id,
      sender: 'AD-HDFCBK',
      rawBody: 'Rs.500.00 debited from A/c XX1234 to VPA swiggy@ybl',
      amountMinor: 50000,
      kind: TxKind.expense,
      merchant: 'swiggy@ybl',
      receivedAt: DateTime(2026, 11, 12, 10, 30),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
  });

  tearDown(() => db.close());

  Future<SharedPreferences> pumpScreen(
    WidgetTester tester,
    _FakeSmsReader reader,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
        smsReaderProvider.overrideWithValue(reader),
      ],
      child: const MaterialApp(home: SmsCaptureScreen()),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    return prefs;
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('asks for SMS permission before scanning', (tester) async {
    final reader = _FakeSmsReader(
      messages: [_debit()],
      permission: false,
    );
    await pumpScreen(tester, reader);

    expect(find.text('Turn payment texts into drafts'), findsOneWidget);
    expect(find.text('Allow SMS access'), findsOneWidget);
    expect(find.textContaining('payment message'), findsNothing);

    await tester.tap(find.text('Allow SMS access'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(reader.permissionRequests, 1);
    expect(find.text('1 payment message found'), findsOneWidget);
    expect(find.text('swiggy@ybl'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('parses payment messages and ignores OTPs', (tester) async {
    final reader = _FakeSmsReader(messages: [
      _debit(),
      SmsMessage(
        id: '11',
        sender: 'AD-HDFCBK',
        body: '123456 is your OTP for a transaction of Rs.500. '
            'Do not share it.',
        receivedAt: DateTime(2026, 11, 12, 11),
      ),
    ]);
    await pumpScreen(tester, reader);

    expect(find.text('1 payment message found'), findsOneWidget);
    expect(find.text('swiggy@ybl'), findsOneWidget);
    expect(find.textContaining('OTP'), findsNothing);
    // Expense shows as a negative signed amount.
    expect(find.text('-₹500'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('dismissing a message remembers it', (tester) async {
    final reader = _FakeSmsReader(messages: [_debit(id: '77')]);
    final prefs = await pumpScreen(tester, reader);

    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(find.text('All caught up'), findsOneWidget);
    expect(prefs.getStringList('sms_processed_ids_v1'), contains('77'));

    await unmount(tester);
  });

  testWidgets('Add opens Quick Entry prefilled and saves as SMS source',
      (tester) async {
    final reader = _FakeSmsReader(messages: [_debit(id: '88')]);
    final prefs = await pumpScreen(tester, reader);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // Category step (prefilled amount > 0 skips amount step)
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('swiggy@ybl'), findsWidgets);

    // Tap Food category -> auto-advances to Account step
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // Account step - tap Cash account -> auto-advances to Note step
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // Note step - tap Continue -> advances to Review step
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // Review step - tap Save
    await tester.tap(find.byKey(const ValueKey('save-button')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(1));
    expect(txs.single.amountMinor, 50000);
    expect(txs.single.kind, TxKind.expense);
    expect(txs.single.source, DataSource.sms);
    expect(prefs.getStringList('sms_processed_ids_v1'), contains('88'));

    await unmount(tester);
  });

  testWidgets('privacy mode masks amounts in the card and raw preview',
      (tester) async {
    SharedPreferences.setMockInitialValues({'privacy_mode': true});
    final reader = _FakeSmsReader(messages: [_debit()]);
    await pumpScreen(tester, reader);

    expect(find.textContaining('₹••••'), findsWidgets);
    expect(find.text('-₹500'), findsNothing);

    await unmount(tester);
  });

  testWidgets('non-Android builds get an explanation instead of a prompt',
      (tester) async {
    final reader = _FakeSmsReader(messages: [], supported: false);
    await pumpScreen(tester, reader);

    expect(find.text('Android only'), findsOneWidget);
    expect(find.text('Allow SMS access'), findsNothing);

    await unmount(tester);
  });

  testWidgets('manual refresh persists drafts for the next visit',
      (tester) async {
    final reader = _FakeSmsReader(messages: [_debit(id: '66')]);
    final prefs = await pumpScreen(tester, reader);

    final cached = SmsPendingStore(prefs).read();
    expect(cached, hasLength(1));
    expect(cached.single.messageId, '66');
    expect(cached.single.amountMinor, 50000);

    await unmount(tester);
  });

  testWidgets('cached drafts survive a failed inbox refresh', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await SmsPendingStore(prefs).write([_cachedDraft()]);
    final reader = _FakeSmsReader(
      messages: const [],
      error: const SmsReadException('permission_denied', 'revoked'),
    );

    await pumpScreen(tester, reader);

    expect(find.text('swiggy@ybl'), findsOneWidget);
    expect(find.text('1 payment message found'), findsOneWidget);
    expect(
      find.text('SMS access is off. These saved drafts are still on this phone.'),
      findsOneWidget,
    );
    expect(find.text('Allow'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('cached drafts are reviewable after access is revoked',
      (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await SmsPendingStore(prefs).write([_cachedDraft()]);
    final reader = _FakeSmsReader(messages: const [], permission: false);

    await pumpScreen(tester, reader);

    expect(find.text('swiggy@ybl'), findsOneWidget);
    expect(find.text('Turn payment texts into drafts'), findsNothing);

    await unmount(tester);
  });

  testWidgets('dismissing removes both the processed id and the cached draft',
      (tester) async {
    final reader = _FakeSmsReader(messages: [_debit(id: '77')]);
    final prefs = await pumpScreen(tester, reader);
    expect(SmsPendingStore(prefs).count, 1);

    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(SmsPendingStore(prefs).read(), isEmpty);
    expect(prefs.getStringList('sms_processed_ids_v1'), contains('77'));

    await unmount(tester);
  });
}
