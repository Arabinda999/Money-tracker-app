import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/domain/models/bill_calendar.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/reminders/bill_calendar_providers.dart';

import 'db_helper.dart';

BillEntry _e(String date, BillKind kind, String title, [int amount = 0]) =>
    BillEntry(dateKey: date, kind: kind, title: title, amountMinor: amount);

/// Subscribes to the provider (Riverpod 3's `StreamProvider.future` alone
/// stays pending until a listener attaches) and returns the first value.
Future<BillCalendar> _firstCalendar(ProviderContainer container) {
  final completer = Completer<BillCalendar>();
  late final ProviderSubscription<AsyncValue<BillCalendar>> sub;
  sub = container.listen(billCalendarProvider, (_, next) {
    if (next.hasValue && !completer.isCompleted) {
      completer.complete(next.requireValue);
    }
  });
  container.read(billCalendarProvider);
  return completer.future
      .timeout(const Duration(seconds: 5))
      .whenComplete(sub.close);
}

void main() {
  group('BillCalendar', () {
    test('groups entries by day and orders EMI, card, reminder, title', () {
      final cal = BillCalendar.from([
        _e('2026-12-05', BillKind.reminder, 'Zeta rent'),
        _e('2026-12-05', BillKind.reminder, 'Alpha bill'),
        _e('2026-12-05', BillKind.card, 'HDFC Millennia'),
        _e('2026-12-05', BillKind.emi, 'Car Loan'),
        _e('2026-12-06', BillKind.emi, 'Home Loan'),
      ]);
      expect(cal.isEmpty, isFalse);
      expect(cal.total, 5);
      final day = cal.forDay(DateTime(2026, 12, 5));
      expect(day.map((e) => e.title).toList(), [
        'Car Loan',
        'HDFC Millennia',
        'Alpha bill',
        'Zeta rent',
      ]);
      expect(cal.forDay(DateTime(2026, 12, 6)), hasLength(1));
      expect(cal.forDay(DateTime(2026, 12, 7)), isEmpty);
    });

    test('forMonth only returns entries inside that month', () {
      final cal = BillCalendar.from([
        _e('2026-11-30', BillKind.emi, 'Nov EMI'),
        _e('2026-12-01', BillKind.card, 'Dec card'),
        _e('2026-12-31', BillKind.reminder, 'Dec reminder'),
        _e('2027-01-01', BillKind.emi, 'Jan EMI'),
      ]);
      expect(
        cal.forMonth(DateTime(2026, 12, 15)).map((e) => e.title).toList(),
        ['Dec card', 'Dec reminder'],
      );
      expect(cal.forMonth(DateTime(2027, 1, 1)), hasLength(1));
      expect(cal.forMonth(DateTime(2026, 10, 1)), isEmpty);
      expect(BillCalendar.empty.isEmpty, isTrue);
    });

    test('gridFor builds Monday-first weeks with padding', () {
      // 1 Dec 2026 is a Tuesday → one leading blank, 31 days → 5 weeks.
      final weeks = BillCalendar.gridFor(DateTime(2026, 12, 10));
      expect(weeks, hasLength(5));
      expect(weeks.every((w) => w.length == 7), isTrue);
      expect(weeks.first[0], isNull);
      expect(weeks.first[1], DateTime(2026, 12, 1));
      expect(weeks.first[6], DateTime(2026, 12, 6));
      expect(weeks[4][2], DateTime(2026, 12, 30));
      expect(weeks[4][3], DateTime(2026, 12, 31));
      expect(weeks[4][4], isNull);

      // 1 Feb 2027 is a Monday → no leading blanks, 28 days → 4 weeks.
      final feb = BillCalendar.gridFor(DateTime(2027, 2, 3));
      expect(feb, hasLength(4));
      expect(feb.first[0], DateTime(2027, 2, 1));
      expect(feb.last[6], DateTime(2027, 2, 28));
    });
  });

  group('bill calendar strings', () {
    test('exist in en/hi/or with placeholders substituted', () {
      final en = AppStrings('en');
      final hi = AppStrings('hi');
      final or = AppStrings('or');

      String sample(AppStrings s) => [
        s.billCalendarTitle,
        s.billCalendarIntro,
        s.billCalendarPrevMonth,
        s.billCalendarNextMonth,
        s.billCalendarToday('21 Dec 2026'),
        s.billCalendarOn('21 Dec 2026'),
        s.billCalendarNothingOnDay,
        s.billCalendarEmptyMonth,
        s.billCalendarLoadFailed,
        s.billKindEmi,
        s.billKindCard,
        s.billKindReminder,
        s.billOverdue,
        s.billDayHas(3),
        s.billDayNone,
      ].join('|');

      for (final s in [en, hi, or]) {
        final text = sample(s);
        for (final key in [
          'billCalendarTitle',
          'billCalendarIntro',
          'billCalendarPrevMonth',
          'billCalendarNextMonth',
          'billCalendarToday',
          'billCalendarOn',
          'billCalendarNothingOnDay',
          'billCalendarEmptyMonth',
          'billCalendarLoadFailed',
          'billKindEmi',
          'billKindCard',
          'billKindReminder',
          'billOverdue',
          'billDayHas',
          'billDayNone',
        ]) {
          expect(text, isNot(contains(key)));
        }
        expect(text, isNot(contains('{')));
        expect(text, isNot(contains('}')));
        expect(s.billCalendarToday('21 Dec 2026'), contains('21 Dec 2026'));
        expect(s.billCalendarOn('21 Dec 2026'), contains('21 Dec 2026'));
        expect(s.billDayHas(3), contains('3'));
      }
      expect(en.billCalendarTitle, 'Bill calendar');
      expect(en.billCalendarToday('21 Dec 2026'), 'Today · 21 Dec 2026');
      expect(en.billCalendarOn('21 Dec 2026'), 'Due 21 Dec 2026');
      expect(en.billDayHas(3), '3 due');
      expect(en.billDayNone, 'nothing due');
      expect(hi.billCalendarTitle, isNot(en.billCalendarTitle));
      expect(or.billCalendarTitle, isNot(en.billCalendarTitle));
      expect(hi.billKindEmi, isNot(en.billKindEmi));
      expect(or.billOverdue, isNot(en.billOverdue));
    });
  });

  group('billCalendarProvider', () {
    late AppDatabase db;

    setUp(() async {
      db = createTestDb();
      await seedBasic(db);
    });

    tearDown(() => db.close());

    test(
      'collects unpaid EMIs, unpaid card balances and standalone reminders',
      () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        // Loan 1 (active): one upcoming EMI + one paid (excluded).
        final loanId = await db
            .into(db.loans)
            .insert(
              LoansCompanion.insert(
                name: 'Car Loan',
                type: LoanType.vehicle,
                principalMinor: 50000000,
                tenureMonths: 12,
                startDate: '2026-01-01',
                createdAt: now,
              ),
            );
        await db
            .into(db.loanInstallments)
            .insert(
              LoanInstallmentsCompanion.insert(
                loanId: loanId,
                seq: 1,
                dueDate: '2026-11-05',
                emiMinor: 2500000,
                principalPartMinor: 2000000,
                interestPartMinor: 500000,
                status: const Value(InstallmentStatus.paid),
              ),
            );
        await db
            .into(db.loanInstallments)
            .insert(
              LoanInstallmentsCompanion.insert(
                loanId: loanId,
                seq: 2,
                dueDate: '2026-12-05',
                emiMinor: 2500000,
                principalPartMinor: 2050000,
                interestPartMinor: 450000,
              ),
            );
        // Loan 2 (soft-deleted): unpaid EMI must be excluded.
        final goneId = await db
            .into(db.loans)
            .insert(
              LoansCompanion.insert(
                name: 'Gone Loan',
                type: LoanType.personal,
                principalMinor: 100000,
                tenureMonths: 1,
                startDate: '2026-01-01',
                createdAt: now,
                deletedAt: const Value(123),
              ),
            );
        await db
            .into(db.loanInstallments)
            .insert(
              LoanInstallmentsCompanion.insert(
                loanId: goneId,
                seq: 1,
                dueDate: '2026-12-09',
                emiMinor: 100000,
                principalPartMinor: 100000,
                interestPartMinor: 0,
              ),
            );

        // Card with an unpaid, partly paid statement (due amount = 5,000 - 2,000)
        // and a paid statement (excluded). Past due date keeps the refresh from
        // re-totalling the synthetic row.
        final cardId = await db
            .into(db.creditCards)
            .insert(
              CreditCardsCompanion.insert(
                nickname: 'HDFC Millennia',
                bank: 'HDFC Bank',
                last4: '4821',
                statementDay: 5,
                dueDay: 25,
                accountId: 1,
                createdAt: now,
              ),
            );
        await db
            .into(db.cardStatements)
            .insert(
              CardStatementsCompanion.insert(
                cardId: cardId,
                cycleStart: '2019-12-06',
                cycleEnd: '2020-01-05',
                statementDate: '2020-01-05',
                dueDate: '2020-01-15',
                totalDueMinor: const Value(500000),
                paidAmountMinor: const Value(200000),
              ),
            );
        await db
            .into(db.cardStatements)
            .insert(
              CardStatementsCompanion.insert(
                cardId: cardId,
                cycleStart: '2019-11-06',
                cycleEnd: '2019-12-05',
                statementDate: '2019-12-05',
                dueDate: '2019-12-15',
                totalDueMinor: const Value(300000),
                isPaid: const Value(true),
              ),
            );

        // Reminders: one active standalone (included); inactive, done and
        // loan/card-linked ones are excluded.
        await db
            .into(db.reminders)
            .insert(
              RemindersCompanion.insert(
                title: 'Rent',
                kind: ReminderKind.rent,
                dueDate: '2026-12-20',
                amountMinor: const Value(1500000),
                createdAt: now,
              ),
            );
        await db
            .into(db.reminders)
            .insert(
              RemindersCompanion.insert(
                title: 'Paused bill',
                kind: ReminderKind.bill,
                dueDate: '2026-12-21',
                isActive: const Value(false),
                createdAt: now,
              ),
            );
        await db
            .into(db.reminders)
            .insert(
              RemindersCompanion.insert(
                title: 'Done bill',
                kind: ReminderKind.bill,
                dueDate: '2026-12-21',
                isDone: const Value(true),
                createdAt: now,
              ),
            );
        await db
            .into(db.reminders)
            .insert(
              RemindersCompanion.insert(
                title: 'Linked EMI reminder',
                kind: ReminderKind.loanEmi,
                dueDate: '2026-12-05',
                linkType: const Value('loan'),
                linkId: Value(loanId),
                createdAt: now,
              ),
            );
        await db
            .into(db.reminders)
            .insert(
              RemindersCompanion.insert(
                title: 'Linked card reminder',
                kind: ReminderKind.cardDue,
                dueDate: '2020-01-15',
                linkType: const Value('card'),
                linkId: Value(cardId),
                createdAt: now,
              ),
            );

        final container = ProviderContainer(
          overrides: [dbProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);

        final cal = await _firstCalendar(container);
        expect(cal.total, 3);

        final emi = cal.forDay(DateTime(2026, 12, 5));
        expect(emi, hasLength(1));
        expect(emi.single.kind, BillKind.emi);
        expect(emi.single.title, 'Car Loan');
        expect(emi.single.amountMinor, 2500000);

        final card = cal.forDay(DateTime(2020, 1, 15));
        expect(card, hasLength(1));
        expect(card.single.kind, BillKind.card);
        expect(card.single.title, 'HDFC Millennia');
        expect(card.single.amountMinor, 300000);

        final reminder = cal.forDay(DateTime(2026, 12, 20));
        expect(reminder, hasLength(1));
        expect(reminder.single.kind, BillKind.reminder);
        expect(reminder.single.title, 'Rent');
        expect(reminder.single.amountMinor, 1500000);

        // Excluded rows left no trace.
        expect(cal.forDay(DateTime(2026, 11, 5)), isEmpty);
        expect(cal.forDay(DateTime(2019, 12, 15)), isEmpty);
        expect(cal.forDay(DateTime(2026, 12, 9)), isEmpty);
        expect(cal.forDay(DateTime(2026, 12, 21)), isEmpty);
      },
    );
  });
}
