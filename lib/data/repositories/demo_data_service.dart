import 'package:drift/drift.dart';

import '../../core/formatting/app_date.dart';
import '../../domain/models/enums.dart';
import '../db/app_database.dart';
import 'repositories.dart';

/// A spend sample: daysAgo, category name, rupees, note, account name.
typedef _Spend = (int, String, int, String, String);

/// A transfer sample: daysAgo, from account, to account, rupees, note.
typedef _Transfer = (int, String, String, int, String);

/// A time-anchored spend: [day] index + slot in minutes after 09:00.
typedef _TimedSpend = (int, int, String, int, String, String);

/// One demo row before it is stamped with a timestamp.
class _Planned {
  final DateTime day;
  final int slot; // minutes after 09:00 on [day]
  final TxKind kind;
  final int? categoryId;
  final int accountId;
  final int? toAccountId;
  final int amountMinor;
  final String note;
  const _Planned(
    this.day,
    this.slot,
    this.kind,
    this.categoryId,
    this.accountId,
    this.toAccountId,
    this.amountMinor,
    this.note,
  );
}

/// Handcrafted, deterministic sample data ("demo mode") for trying the
/// dashboard, charts and reports on a fresh install.
///
/// The toggle is **non-destructive**: rows are inserted with `isDemo = true`
/// alongside real data, and turning it off hard-deletes exactly those rows.
/// Every row is anchored to "N days ago" or to the current income-day month
/// window, so a re-load always lands in sensible places relative to *today*.
class DemoDataService {
  /// Prefs-table key marking whether demo data is currently loaded.
  static const prefKey = 'demo';

  final AppDatabase db;
  DemoDataService(this.db);

  /// Today + yesterday, pinned so the Today and Week views are never empty —
  /// even on weekends. Fields: daysAgo, slot (min after 09:00), category,
  /// rupees, note, account.
  static const _pinned = <_TimedSpend>[
    (0, -60, 'Food & Dining', 20, 'Morning chai', 'Cash'),
    (0, -15, 'Transport', 45, 'Auto to metro', 'Cash'),
    (0, 255, 'Food & Dining', 180, 'Lunch thali', 'UPI / Bank'),
    (1, -60, 'Food & Dining', 20, 'Morning chai', 'Cash'),
    (1, -15, 'Transport', 45, 'Auto ride', 'Cash'),
    (1, 615, 'Groceries', 415, 'Blinkit top-up', 'UPI / Bank'),
  ];

  /// One-off spends across the last ~5 weeks.
  static const _oneOffs = <_Spend>[
    (2, 'Food & Dining', 620, 'Dinner with family', 'Credit Card'),
    (3, 'Groceries', 780, 'DMart run', 'UPI / Bank'),
    (4, 'Entertainment', 460, 'Movie tickets', 'Credit Card'),
    (5, 'Transport', 800, 'Petrol top-up', 'UPI / Bank'),
    (6, 'Health', 350, 'Medicines', 'Cash'),
    (7, 'Groceries', 320, 'Fruits & greens', 'Cash'),
    (8, 'Food & Dining', 460, 'Swiggy dinner', 'UPI / Bank'),
    (9, 'Shopping', 1299, 'Amazon — earphones', 'Credit Card'),
    (10, 'Utilities', 1240, 'Electricity bill', 'UPI / Bank'),
    (11, 'Mobile & Internet', 299, 'Jio recharge', 'UPI / Bank'),
    (12, 'Food & Dining', 740, 'Birthday treat', 'Credit Card'),
    (13, 'Groceries', 650, 'Weekly sabzi', 'Cash'),
    (15, 'Entertainment', 460, 'Movie night', 'Credit Card'),
    (16, 'Food & Dining', 560, 'Weekend dinner', 'UPI / Bank'),
    (17, 'Personal Care', 400, 'Salon haircut', 'Cash'),
    (18, 'Transport', 800, 'Petrol', 'UPI / Bank'),
    (19, 'Groceries', 540, 'Vegetables & milk', 'UPI / Bank'),
    (20, 'Food & Dining', 490, 'Zomato dinner', 'UPI / Bank'),
    (22, 'Groceries', 1120, 'Monthly provisions', 'UPI / Bank'),
    (23, 'Food & Dining', 640, 'Team lunch', 'Credit Card'),
    (25, 'Health', 560, 'Lab test', 'UPI / Bank'),
    (26, 'Food & Dining', 530, 'Family dinner out', 'Credit Card'),
    (27, 'Groceries', 340, 'Milk & eggs', 'Cash'),
    (29, 'Shopping', 1499, 'Myntra kurta set', 'Credit Card'),
    (31, 'Groceries', 980, 'Grocery stock-up', 'UPI / Bank'),
    (33, 'Food & Dining', 470, 'Dinner out', 'UPI / Bank'),
  ];

  /// The daily routine: weekday chai + auto ride, plus a Saturday delivery.
  static List<_TimedSpend> _routine(DateTime now) {
    final out = <_TimedSpend>[];
    for (var d = 2; d <= 34; d++) {
      final weekday = AppDate.civil(
        now,
      ).subtract(Duration(days: d)).weekday; // Mon=1..Sun=7
      if (weekday >= 1 && weekday <= 5) {
        out.add((d, 0, 'Food & Dining', 20, 'Morning chai', 'Cash'));
        out.add((d, 53, 'Transport', 45, 'Auto ride', 'Cash'));
      } else if (weekday == 6) {
        out.add((d, 340, 'Food & Dining', 280, 'Swiggy lunch', 'UPI / Bank'));
      }
    }
    return out;
  }

  static const _transfers = <_Transfer>[
    (6, 'Cash', 'Wallet', 500, 'Cash to wallet'),
    (20, 'UPI / Bank', 'Cash', 2000, 'ATM withdrawal'),
  ];

  /// Demo envelopes: category name, rupees, rollover. Amounts sit against the
  /// demo spend so the Budgets screen shows a healthy mix of green / watch /
  /// over states. Overall monthly budget = ₹30,000 (demo month ≈ ₹26.7k → 89%).
  static const _demoBudgets = <(String, int, bool)>[
    ('Food & Dining', 3000, false),
    ('Groceries', 3000, true),
    ('Transport', 1200, false),
    ('Entertainment', 800, false),
    ('Utilities', 1500, false),
  ];
  static const _demoOverallBudgetMinor = 3000000;

  /// Loads the dataset (clearing any previous demo rows first) and marks the
  /// toggle active. Safe to call repeatedly — it never duplicates.
  Future<void> load() async {
    await removeRows();

    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final catIds = <String, int>{
      for (final c in await db.select(db.categories).get()) c.name: c.id,
    };
    final accIds = <String, int>{
      for (final a in await db.select(db.accounts).get()) a.name: a.id,
    };
    if (accIds.isEmpty) return; // no accounts seeded yet — nothing to attach to

    int acc(String name) => accIds[name] ?? accIds.values.first;
    int? cat(String name) => catIds[name];

    final window = MonthWindow.fromCustomStart(
      await _incomeDay(),
      AppDate.civil(now),
    );

    final planned = <_Planned>[];
    var idx = 0;
    int nextSlot() => (idx++ * 53) % 600; // deterministic 09:00–18:59 spread
    DateTime day(int daysAgo) =>
        AppDate.civil(now).subtract(Duration(days: daysAgo));

    void spend(_TimedSpend t) {
      final (d, slot, catName, rupees, note, accName) = t;
      planned.add(
        _Planned(
          day(d),
          slot,
          TxKind.expense,
          cat(catName),
          acc(accName),
          null,
          rupees * 100,
          note,
        ),
      );
    }

    // Pinned today/yesterday + the weekday routine.
    for (final t in _pinned) {
      spend(t);
    }
    for (final t in _routine(now)) {
      spend(t);
    }
    // One-off spends.
    for (final (d, catName, rupees, note, accName) in _oneOffs) {
      planned.add(
        _Planned(
          day(d),
          nextSlot(),
          TxKind.expense,
          cat(catName),
          acc(accName),
          null,
          rupees * 100,
          note,
        ),
      );
    }
    // A little income besides salary.
    planned.add(
      _Planned(
        day(9),
        420,
        TxKind.income,
        cat('Refunds & Cashback'),
        acc('UPI / Bank'),
        null,
        12500,
        'Amazon cashback',
      ),
    );
    // Window-anchored big lines: salary at window start, rent and SIP after.
    planned.add(
      _Planned(
        window.start,
        60,
        TxKind.income,
        cat('Salary'),
        acc('UPI / Bank'),
        null,
        6200000,
        'Monthly salary',
      ),
    );
    planned.add(
      _Planned(
        window.start.add(const Duration(days: 2)),
        30,
        TxKind.expense,
        cat('Rent'),
        acc('UPI / Bank'),
        null,
        1200000,
        'House rent',
      ),
    );
    planned.add(
      _Planned(
        window.start.add(const Duration(days: 3)),
        15,
        TxKind.expense,
        cat('Investments & SIP'),
        acc('UPI / Bank'),
        null,
        500000,
        'Monthly SIP',
      ),
    );
    // Transfers between accounts.
    for (final (d, fromName, toName, rupees, note) in _transfers) {
      planned.add(
        _Planned(
          day(d),
          nextSlot(),
          TxKind.transfer,
          null,
          acc(fromName),
          acc(toName),
          rupees * 100,
          note,
        ),
      );
    }

    await db.batch((b) {
      for (final p in planned) {
        var at = DateTime(p.day.year, p.day.month, p.day.day, 9, p.slot);
        if (at.isAfter(now)) at = now.subtract(const Duration(minutes: 1));
        b.insert(
          db.transactions,
          TransactionsCompanion.insert(
            kind: p.kind,
            amountMinor: p.amountMinor,
            categoryId: Value(p.categoryId),
            accountId: p.accountId,
            toAccountId: Value(p.toAccountId),
            dateKey: AppDate.dateKey(at),
            occurredAt: at.millisecondsSinceEpoch,
            note: Value(p.note),
            currency: 'INR',
            source: const Value(DataSource.manual),
            isDemo: const Value(true),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );
      }
    });

    await _seedDemoBudgets(catIds, nowMs);
    await _seedDemoLoans(accIds, nowMs);
    await _seedDemoCards(catIds, accIds, nowMs);
    await _seedDemoReminders(nowMs);
    await _seedDemoGold(accIds, nowMs);

    await _setActive(true);
  }

  /// Three demo holdings — a 22K necklace, a 24K coin and a sold 18K
  /// bracelet — so the Gold tab has a portfolio on first open.
  ///
  /// Accounts are resolved by name (never hardcoded ids) so the rows satisfy
  /// the foreign key on a freshly seeded database.
  Future<void> _seedDemoGold(Map<String, int> accIds, int nowMs) async {
    final cash = accIds['Cash'] ?? accIds.values.first;
    final bank = accIds['UPI / Bank'] ?? accIds.values.first;

    await db.batch((b) {
      b.insert(
        db.goldHoldings,
        GoldHoldingsCompanion.insert(
          dateKey: '2024-01-15',
          purity: GoldPurity.k22,
          grams: 10.5,
          purchasePricePerGramMinor: 520000,
          makingChargesMinor: const Value(150000),
          accountId: bank,
          vendor: const Value('Tanishq'),
          notes: const Value('Wedding necklace'),
          isDemo: const Value(true),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
      b.insert(
        db.goldHoldings,
        GoldHoldingsCompanion.insert(
          dateKey: '2024-06-20',
          purity: GoldPurity.k24,
          grams: 5.0,
          purchasePricePerGramMinor: 580000,
          makingChargesMinor: const Value(50000),
          accountId: bank,
          vendor: const Value('MMTC-PAMP'),
          notes: const Value('Gold coin 5g'),
          isDemo: const Value(true),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
      b.insert(
        db.goldHoldings,
        GoldHoldingsCompanion.insert(
          dateKey: '2023-11-02',
          purity: GoldPurity.k18,
          grams: 20.0,
          purchasePricePerGramMinor: 380000,
          makingChargesMinor: const Value(200000),
          accountId: cash,
          vendor: const Value('Local jeweller'),
          notes: const Value('Bracelet'),
          isSold: const Value(true),
          soldDateKey: const Value('2025-01-10'),
          soldPricePerGramMinor: const Value(450000),
          isDemo: const Value(true),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
    });
  }

  /// A realistic reminder mix: overdue, due in a couple of days, and monthly.
  Future<void> _seedDemoReminders(int nowMs) async {
    final today = AppDate.civil(DateTime.now());
    final nextMonth = DateTime(today.year, today.month + 1, 1);

    await db.batch((b) {
      b.insert(
        db.reminders,
        RemindersCompanion.insert(
          title: 'LIC premium',
          kind: ReminderKind.insurance,
          amountMinor: const Value(1525000),
          dueDate: AppDate.dateKey(today.subtract(const Duration(days: 4))),
          dueTime: const Value('09:00'),
          leads: const Value('7,3,1,0'),
          repeat: const Value(RepeatKind.untilPaid),
          anchorDay: Value(today.subtract(const Duration(days: 4)).day),
          isDemo: const Value(true),
          createdAt: nowMs,
        ),
      );
      b.insert(
        db.reminders,
        RemindersCompanion.insert(
          title: 'HDFC Millennia bill',
          kind: ReminderKind.cardDue,
          amountMinor: const Value(237900),
          dueDate: AppDate.dateKey(today.add(const Duration(days: 2))),
          dueTime: const Value('18:00'),
          leads: const Value('3,1,0'),
          repeat: const Value(RepeatKind.monthly),
          anchorDay: Value(today.add(const Duration(days: 2)).day),
          isDemo: const Value(true),
          createdAt: nowMs,
        ),
      );
      b.insert(
        db.reminders,
        RemindersCompanion.insert(
          title: 'Electricity bill',
          kind: ReminderKind.bill,
          amountMinor: const Value(186000),
          dueDate: AppDate.dateKey(today.add(const Duration(days: 5))),
          dueTime: const Value('10:00'),
          leads: const Value('3,1,0'),
          isDemo: const Value(true),
          createdAt: nowMs,
        ),
      );
      b.insert(
        db.reminders,
        RemindersCompanion.insert(
          title: 'House rent',
          kind: ReminderKind.rent,
          amountMinor: const Value(2500000),
          dueDate: AppDate.dateKey(nextMonth),
          dueTime: const Value('09:00'),
          leads: const Value('3,1,0'),
          repeat: const Value(RepeatKind.monthly),
          anchorDay: const Value(1),
          isDemo: const Value(true),
          createdAt: nowMs,
        ),
      );
      b.insert(
        db.reminders,
        RemindersCompanion.insert(
          title: 'Nifty 50 SIP',
          kind: ReminderKind.sip,
          amountMinor: const Value(500000),
          dueDate: AppDate.dateKey(today.add(const Duration(days: 10))),
          dueTime: const Value('08:00'),
          leads: const Value('1,0'),
          repeat: const Value(RepeatKind.monthly),
          anchorDay: Value(today.add(const Duration(days: 10)).day),
          isDemo: const Value(true),
          createdAt: nowMs,
        ),
      );
    });
  }

  /// Overall + per-category demo envelopes (removed together with the rows).
  ///
  /// Never shadows a real budget the user already set: if an active non-demo
  /// overall budget exists, no demo overall row is added, and a demo envelope
  /// is skipped for any category that already has a real active envelope.
  /// Otherwise the app would hold two active budgets for the same target.
  Future<void> _seedDemoBudgets(Map<String, int> catIds, int nowMs) async {
    final real = await (db.select(
      db.budgets,
    )..where((b) => b.isActive.equals(true) & b.isDemo.equals(false))).get();
    final hasRealOverall = real.any((b) => b.categoryId == null);
    final realEnvelopeCategories = real
        .map((b) => b.categoryId)
        .whereType<int>()
        .toSet();
    await db.batch((b) {
      if (!hasRealOverall) {
        b.insert(
          db.budgets,
          BudgetsCompanion.insert(
            categoryId: const Value(null),
            amountMinor: _demoOverallBudgetMinor,
            isDemo: const Value(true),
            createdAt: nowMs,
          ),
        );
      }
      for (final (name, rupees, roll) in _demoBudgets) {
        final id = catIds[name];
        if (id == null || realEnvelopeCategories.contains(id)) continue;
        b.insert(
          db.budgets,
          BudgetsCompanion.insert(
            categoryId: Value(id),
            amountMinor: rupees * 100,
            rollover: Value(roll),
            isDemo: const Value(true),
            createdAt: nowMs,
          ),
        );
      }
    });
  }

  /// Two demo EMI loans: a personal loan a few months in and a car loan about
  /// a year in. Installments whose due date has passed are marked paid
  /// silently (no expense transactions — the demo ledger stays small).
  Future<void> _seedDemoLoans(Map<String, int> accIds, int nowMs) async {
    final bank = accIds['UPI / Bank'] ?? accIds.values.first;
    final repo = LoanRepository(db);
    final now = AppDate.civil(DateTime.now());

    Future<void> seed({
      required String name,
      required LoanType type,
      required int principalRupees,
      required double ratePct,
      required int tenureMonths,
      required int monthsIn,
      required int dueDay,
    }) async {
      final start = AppDate.addMonths(
        DateTime(now.year, now.month, 1),
        -monthsIn,
      );
      final id = await repo.createLoan(
        name: name,
        type: type,
        principalMinor: principalRupees * 100,
        annualRatePct: ratePct,
        rateKind: RateKind.reducing,
        tenureMonths: tenureMonths,
        startDate: start,
        dueDay: dueDay,
        accountId: bank,
        isDemo: true,
      );
      final rows = await repo.installmentsOnce(id);
      // Keep at least 4 upcoming EMIs so the detail screen has a schedule to
      // show and a prepayment to try.
      final paid = <LoanInstallment>[
        for (final r in rows)
          if (AppDate.parseKey(r.dueDate).isBefore(now) ||
              AppDate.parseKey(r.dueDate).isAtSameMomentAs(now))
            r,
      ].take(rows.length - 4).toList();
      for (final r in paid) {
        await (db.update(
          db.loanInstallments,
        )..where((i) => i.id.equals(r.id))).write(
          LoanInstallmentsCompanion(
            status: const Value(InstallmentStatus.paid),
            paidOn: Value(r.dueDate),
          ),
        );
      }
    }

    await seed(
      name: 'HDFC Personal Loan',
      type: LoanType.personal,
      principalRupees: 200000,
      ratePct: 13.5,
      tenureMonths: 24,
      monthsIn: 7,
      dueDay: 10,
    );
    await seed(
      name: 'SBI Car Loan',
      type: LoanType.vehicle,
      principalRupees: 450000,
      ratePct: 9.2,
      tenureMonths: 48,
      monthsIn: 13,
      dueDay: 5,
    );
  }

  /// Two demo credit cards with real statement history:
  ///
  /// * **HDFC Millennia** (statement on the 5th, bill due the 25th, limit
  ///   ₹1.5 L on the default 'Credit Card' account): ₹7,150 spent in the
  ///   5 Oct cycle, settled in full by the payment on the 20th; the 5 Nov
  ///   cycle carries ₹3,869 of card one-offs — unpaid, due the 25th; the
  ///   open cycle has ₹2,379 so far.
  /// * **Axis Ace** (statement on the 20th, bill due the 5th, limit ₹2 L on
  ///   its own demo 'Axis Card' account): ₹5,200 October statement paid in
  ///   full — "All bills paid"; ₹2,040 sits in the open cycle.
  ///
  /// Spends and bill payments are ordinary transactions on the card
  /// accounts (with `cardId` stamped for attribution); the statements
  /// themselves are materialized by `CardRepository.refreshStatements`, so
  /// totals always derive from the actual ledger.
  Future<void> _seedDemoCards(
    Map<String, int> catIds,
    Map<String, int> accIds,
    int nowMs,
  ) async {
    final now = AppDate.civil(DateTime.now());
    final repo = CardRepository(db);

    // The Axis card gets its own demo account (removable with the toggle);
    // the HDFC card rides the seeded default 'Credit Card' account whose
    // one-off spends already form part of its statement history.
    var axisAcc = accIds['Axis Card'];
    axisAcc ??= await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            name: 'Axis Card',
            type: AccountType.card,
            emoji: '💳',
            colorValue: 0xFF6A4DE8,
            isDemo: const Value(true),
            createdAt: nowMs,
          ),
        );
    final hdfcAcc = accIds['Credit Card'] ?? accIds.values.first;
    final upi = accIds['UPI / Bank'] ?? accIds.values.first;

    Future<void> cardTxn({
      required int daysAgo,
      required int accountId,
      int? toAccountId,
      int? cardId,
      required int rupees,
      required String note,
      String? catName,
    }) async {
      final day = now.subtract(Duration(days: daysAgo));
      var at = DateTime(
        day.year,
        day.month,
        day.day,
        9,
        (daysAgo * 7 + 31) % 600,
      );
      if (at.isAfter(DateTime.now())) {
        at = DateTime.now().subtract(const Duration(minutes: 1));
      }
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              kind: toAccountId == null ? TxKind.expense : TxKind.transfer,
              amountMinor: rupees * 100,
              categoryId: Value(catName == null ? null : catIds[catName]),
              accountId: accountId,
              toAccountId: Value(toAccountId),
              dateKey: AppDate.dateKey(at),
              occurredAt: at.millisecondsSinceEpoch,
              note: Value(note),
              currency: 'INR',
              cardId: Value(cardId),
              isDemo: const Value(true),
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
    }

    final hdfcId = await repo.createCard(
      nickname: 'HDFC Millennia',
      bank: 'HDFC Bank',
      last4: '4821',
      limitMinor: 15000000,
      statementDay: 5,
      dueDay: 25,
      accountId: hdfcAcc,
      isDemo: true,
      createdAt: now.subtract(const Duration(days: 75)),
    );
    final axisCardId = await repo.createCard(
      nickname: 'Axis Ace',
      bank: 'Axis Bank',
      last4: '7734',
      limitMinor: 20000000,
      statementDay: 20,
      dueDay: 5,
      accountId: axisAcc,
      isDemo: true,
      createdAt: now.subtract(const Duration(days: 70)),
    );

    // HDFC history: the ₹7,150 October statement is settled by the payment
    // on the 20th; the November bill comes from the existing one-offs and
    // stays open for the walkthrough's "Pay bill".
    await cardTxn(
      daysAgo: 55,
      accountId: hdfcAcc,
      cardId: hdfcId,
      rupees: 2300,
      note: 'Amazon — new headphones',
      catName: 'Shopping',
    );
    await cardTxn(
      daysAgo: 45,
      accountId: hdfcAcc,
      cardId: hdfcId,
      rupees: 4850,
      note: 'Full-body health checkup',
      catName: 'Health',
    );
    await cardTxn(
      daysAgo: 28,
      accountId: upi,
      toAccountId: hdfcAcc,
      cardId: hdfcId,
      rupees: 7150,
      note: 'HDFC Millennia bill payment',
    );

    // Axis history: ₹5,200 statement settled; ₹2,040 in the open cycle.
    await cardTxn(
      daysAgo: 48,
      accountId: axisAcc,
      cardId: axisCardId,
      rupees: 5200,
      note: 'Festival shopping',
      catName: 'Shopping',
    );
    await cardTxn(
      daysAgo: 13,
      accountId: axisAcc,
      cardId: axisCardId,
      rupees: 1150,
      note: 'Dental checkup',
      catName: 'Health',
    );
    await cardTxn(
      daysAgo: 6,
      accountId: axisAcc,
      cardId: axisCardId,
      rupees: 890,
      note: 'Winter jacket',
      catName: 'Shopping',
    );
    await cardTxn(
      daysAgo: 14,
      accountId: upi,
      toAccountId: axisAcc,
      cardId: axisCardId,
      rupees: 5200,
      note: 'Axis Ace bill payment',
    );

    // Materialize statements so the tab is complete on first open.
    final hdfc = await repo.cardById(hdfcId);
    if (hdfc != null) await repo.refreshStatements(hdfc);
    final axis = await repo.cardById(axisCardId);
    if (axis != null) await repo.refreshStatements(axis);
  }

  /// Removes every demo row. Real data is never touched — demo *accounts*
  /// (e.g. 'Axis Card') are deleted only when no real row references them.
  Future<void> removeRows() async {
    // Reminders and UPI mandates are standalone (no foreign keys) - remove
    // them first so a demo toggle never leaves stale rows behind.
    await (db.delete(db.reminders)..where((r) => r.isDemo.equals(true))).go();
    await (db.delete(
      db.upiMandates,
    )..where((m) => m.isDemo.equals(true))).go();

    // Gold rows reference accounts, so they must go before demo accounts.
    await (db.delete(
      db.goldHoldings,
    )..where((g) => g.isDemo.equals(true))).go();

    // Transactions go first — they foreign-key into cards, loans and the
    // demo accounts, so every referenced row must outlive them until now.
    await (db.delete(
      db.transactions,
    )..where((t) => t.isDemo.equals(true))).go();
    await (db.delete(
      db.cardStatements,
    )..where((s) => s.isDemo.equals(true))).go();

    // A demo card can still be referenced by *real* history — e.g. a bill
    // payment the user recorded while trying the sample cards. The ledger
    // entry must survive demo cleanup, so drop only the link first. The
    // statements delete also catches rows created before the demo flag
    // existed, which would otherwise block the card delete.
    final demoCardIds = [
      for (final c in await (db.select(
        db.creditCards,
      )..where((c) => c.isDemo.equals(true))).get())
        c.id,
    ];
    if (demoCardIds.isNotEmpty) {
      await (db.delete(
        db.cardStatements,
      )..where((s) => s.cardId.isIn(demoCardIds))).go();
      await (db.update(db.transactions)
            ..where((t) => t.cardId.isIn(demoCardIds)))
          .write(const TransactionsCompanion(cardId: Value(null)));
    }
    await (db.delete(db.creditCards)..where((c) => c.isDemo.equals(true))).go();
    await (db.delete(db.budgets)..where((b) => b.isDemo.equals(true))).go();
    await (db.delete(
      db.loanInstallments,
    )..where((i) => i.isDemo.equals(true))).go();

    // Same rule for a demo loan that a real transaction points at.
    final demoLoanIds = [
      for (final l in await (db.select(
        db.loans,
      )..where((l) => l.isDemo.equals(true))).get())
        l.id,
    ];
    if (demoLoanIds.isNotEmpty) {
      await (db.update(db.transactions)
            ..where((t) => t.loanId.isIn(demoLoanIds)))
          .write(const TransactionsCompanion(loanId: Value(null)));
    }
    await (db.delete(db.loans)..where((l) => l.isDemo.equals(true))).go();

    final demoAccounts = await (db.select(
      db.accounts,
    )..where((a) => a.isDemo.equals(true))).get();
    for (final a in demoAccounts) {
      if (await _accountInUseByRealData(a.id)) continue;
      await (db.delete(db.accounts)..where((x) => x.id.equals(a.id))).go();
    }
  }

  /// True while any non-demo row still points at [accountId]: live
  /// transactions, a real credit card, a loan or a recurring rule.
  Future<bool> _accountInUseByRealData(int accountId) async {
    final txnCount = db.transactions.id.count();
    final txQ = db.selectOnly(db.transactions)..addColumns([txnCount]);
    txQ.where(
      db.transactions.deletedAt.isNull() &
          db.transactions.isDemo.equals(false) &
          (db.transactions.accountId.equals(accountId) |
              db.transactions.toAccountId.equals(accountId)),
    );
    if (((await txQ.getSingle()).read(txnCount) ?? 0) > 0) return true;

    final cardCount = db.creditCards.id.count();
    final cardQ = db.selectOnly(db.creditCards)..addColumns([cardCount]);
    cardQ.where(
      db.creditCards.isDemo.equals(false) &
          db.creditCards.accountId.equals(accountId),
    );
    if (((await cardQ.getSingle()).read(cardCount) ?? 0) > 0) return true;

    final loanCount = db.loans.id.count();
    final loanQ = db.selectOnly(db.loans)..addColumns([loanCount]);
    loanQ.where(db.loans.accountId.equals(accountId));
    if (((await loanQ.getSingle()).read(loanCount) ?? 0) > 0) return true;

    final ruleCount = db.recurringRules.id.count();
    final ruleQ = db.selectOnly(db.recurringRules)..addColumns([ruleCount]);
    ruleQ.where(db.recurringRules.accountId.equals(accountId));
    if (((await ruleQ.getSingle()).read(ruleCount) ?? 0) > 0) return true;

    return false;
  }

  /// Turns demo mode off: clears the rows and resets the toggle.
  Future<void> remove() async {
    await removeRows();
    await _setActive(false);
  }

  Future<bool> isActive() async {
    final row = await (db.select(
      db.prefs,
    )..where((p) => p.key.equals(prefKey))).getSingleOrNull();
    return row?.value == '1';
  }

  Future<void> _setActive(bool v) => db
      .into(db.prefs)
      .insertOnConflictUpdate(
        PrefsCompanion.insert(key: prefKey, value: v ? '1' : '0'),
      );

  Future<int> _incomeDay() async {
    final profile = await (db.select(db.profiles)..limit(1)).getSingleOrNull();
    return profile?.incomeDay ?? 1;
  }
}
