import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';

/// One card as the Loans & Cards tab renders it.
typedef CardRowData = CardSummary;

/// Everything the cards section of the tab renders.
class CardsViewData {
  final List<CardRowData> cards;

  /// Sum owed across cards + sum of limits (for the section strip).
  final int totalOwedMinor;
  final int totalLimitMinor;

  const CardsViewData({
    required this.cards,
    required this.totalOwedMinor,
    required this.totalLimitMinor,
  });

  bool get isEmpty => cards.isEmpty;
}

/// Master stream: refreshes statements (idempotent) then derives numbers
/// whenever cards, statements, transactions or accounts change. One-shot
/// fetches only — `tableUpdates` is the reactivity channel.
final cardsViewProvider = StreamProvider<CardsViewData>((ref) {
  final db = ref.watch(dbProvider);
  // Captured before the first await: never touch `ref` after an await —
  // invalidation can dispose the provider mid-flight.
  final cardRepo = ref.read(cardRepoProvider);
  return _cardsStream(db, cardRepo);
});

Stream<CardsViewData> _cardsStream(
  AppDatabase db,
  CardRepository cardRepo,
) async* {
  Future<CardsViewData> compute() async {
    final cards = await cardRepo.cardsOnce();
    final rows = <CardRowData>[];
    for (final c in cards) {
      await cardRepo.refreshStatements(c);
      rows.add(await cardRepo.summaryOnce(c));
    }
    final owed = rows.fold<int>(0, (s, r) => s + r.owedMinor);
    final limit = rows.fold<int>(0, (s, r) => s + r.limitMinor);
    return CardsViewData(
      cards: rows,
      totalOwedMinor: owed,
      totalLimitMinor: limit,
    );
  }

  yield await compute();
  await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables(
      {db.creditCards, db.cardStatements, db.transactions, db.accounts}))) {
    yield await compute();
  }
}

/// Everything the card detail screen renders.
class CardDetailData {
  final CreditCard card;
  final List<CardStatement> statements;

  /// Oldest unsettled statement — the bill to pay (null when up to date).
  final CardStatement? openBill;

  final int owedMinor;

  /// The open cycle (since the last statement date).
  final String cycleStartKey;
  final String nextStatementKey;

  /// Spends in the open cycle.
  final int currentCycleSpendMinor;

  /// This cycle's transactions, newest first.
  final List<(Transaction, Category?)> cycleTxns;

  const CardDetailData({
    required this.card,
    required this.statements,
    required this.openBill,
    required this.owedMinor,
    required this.cycleStartKey,
    required this.nextStatementKey,
    required this.currentCycleSpendMinor,
    required this.cycleTxns,
  });

  double get utilization => card.limitMinor <= 0
      ? 0
      : (owedMinor / card.limitMinor).clamp(0.0, 1.0);
}

/// Detail stream for one card — same one-shot pattern as the master stream.
final cardDetailProvider = StreamProvider.autoDispose
    .family<CardDetailData?, int>((ref, cardId) {
  final db = ref.watch(dbProvider);
  final cardRepo = ref.read(cardRepoProvider);
  return _cardDetailStream(db, cardRepo, cardId);
});

Stream<CardDetailData?> _cardDetailStream(
  AppDatabase db,
  CardRepository cardRepo,
  int cardId,
) async* {
  Future<CardDetailData?> compute() async {
    final card = await cardRepo.cardById(cardId);
    if (card == null) return null;
    await cardRepo.refreshStatements(card);
    final summary = await cardRepo.summaryOnce(card);
    final txns = await cardRepo.txnsInWindowOnce(
        card.accountId, summary.cycleStartKey, summary.nextStatementKey);
    return CardDetailData(
      card: card,
      statements: await cardRepo.statementsOnce(card.id),
      openBill: summary.openBill,
      owedMinor: summary.owedMinor,
      cycleStartKey: summary.cycleStartKey,
      nextStatementKey: summary.nextStatementKey,
      currentCycleSpendMinor: summary.currentCycleSpendMinor,
      cycleTxns: txns,
    );
  }

  yield await compute();
  await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables(
      {db.creditCards, db.cardStatements, db.transactions}))) {
    yield await compute();
  }
}
