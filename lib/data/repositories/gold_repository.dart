/// Repository for Gold Holdings.
library;

import 'package:drift/drift.dart';
import 'package:arabinda_money/data/db/app_database.dart' as db;
import 'package:arabinda_money/domain/models/gold_holding.dart';
import 'package:arabinda_money/domain/models/enums.dart';

class GoldRepository {
  GoldRepository(this._db);

  final db.AppDatabase _db;

  /// Stream of all holdings (active + sold), newest first.
  Stream<List<GoldHolding>> watchAll() {
    return (_db.select(_db.goldHoldings)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map(_mapRow).toList());
  }

  /// Stream of active (unsold) holdings only.
  Stream<List<GoldHolding>> watchActive() {
    return (_db.select(_db.goldHoldings)
          ..where((t) => t.isSold.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map(_mapRow).toList());
  }

  /// Stream of sold holdings only.
  Stream<List<GoldHolding>> watchSold() {
    return (_db.select(_db.goldHoldings)
          ..where((t) => t.isSold.equals(true))
          ..orderBy([(t) => OrderingTerm.desc(t.soldDateKey)]))
        .watch()
        .map((rows) => rows.map(_mapRow).toList());
  }

  /// Get a single holding by ID.
  Future<GoldHolding?> getById(int id) {
    return (_db.select(_db.goldHoldings)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull()
        .then((row) => row != null ? _mapRow(row) : null);
  }

  /// Insert a new holding.
  Future<int> insert(GoldHolding holding) {
    return _db.into(_db.goldHoldings).insert(holding.toCompanion());
  }

  /// Update an existing holding.
  Future<bool> update(GoldHolding holding) {
    return _db.update(_db.goldHoldings).replace(holding.toCompanion());
  }

  /// Delete a holding (hard delete - for demo data cleanup).
  Future<int> delete(int id) {
    return (_db.delete(_db.goldHoldings)..where((t) => t.id.equals(id))).go();
  }

  /// Mark as sold.
  Future<int> markSold({
    required int id,
    required String soldDateKey,
    required int soldPricePerGramMinor,
  }) {
    return (_db.update(_db.goldHoldings)
          ..where((t) => t.id.equals(id)))
        .write(db.GoldHoldingsCompanion(
      isSold: const Value(true),
      soldDateKey: Value(soldDateKey),
      soldPricePerGramMinor: Value(soldPricePerGramMinor),
      updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
    ));
  }

  /// Get summary stats for portfolio.
  Future<({int totalGramsMilli, int totalInvestedMinor, int activeCount, int soldCount})> getSummary() async {
    final active = await (_db.select(_db.goldHoldings)
          ..where((t) => t.isSold.equals(false)))
        .get();

    final sold = await (_db.select(_db.goldHoldings)
          ..where((t) => t.isSold.equals(true)))
        .get();

    int totalGramsMilli = 0;
    int totalInvestedMinor = 0;
    for (final row in active) {
      totalGramsMilli += (row.grams * 1000).round();
      totalInvestedMinor += (row.purchasePricePerGramMinor * row.grams).round() + row.makingChargesMinor;
    }

    return (
      totalGramsMilli: totalGramsMilli,
      totalInvestedMinor: totalInvestedMinor,
      activeCount: active.length,
      soldCount: sold.length,
    );
  }

  /// Demo data insertion
  Future<void> insertDemoData() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final demoHoldings = [
      db.GoldHoldingsCompanion.insert(
        dateKey: '2024-01-15',
        purity: GoldPurity.k22,
        grams: 10.5,
        purchasePricePerGramMinor: 520000,
        makingChargesMinor: const Value(150000),
        accountId: 1,
        vendor: Value('Tanishq'),
        notes: Value('Wedding necklace'),
        isDemo: Value(true),
        createdAt: now,
        updatedAt: now,
      ),
      db.GoldHoldingsCompanion.insert(
        dateKey: '2024-06-20',
        purity: GoldPurity.k24,
        grams: 5.0,
        purchasePricePerGramMinor: 580000,
        makingChargesMinor: const Value(50000),
        accountId: 2,
        vendor: Value('MMTC-PAMP'),
        notes: Value('Gold coin 5g'),
        isDemo: Value(true),
        createdAt: now,
        updatedAt: now,
      ),
      db.GoldHoldingsCompanion.insert(
        dateKey: '2023-11-02',
        purity: GoldPurity.k18,
        grams: 20.0,
        purchasePricePerGramMinor: 380000,
        makingChargesMinor: const Value(200000),
        accountId: 1,
        vendor: Value('Local jeweller'),
        notes: Value('Bracelet'),
        isSold: Value(true),
        soldDateKey: Value('2025-01-10'),
        soldPricePerGramMinor: Value(450000),
        isDemo: Value(true),
        createdAt: now,
        updatedAt: now,
      ),
    ];

    await _db.batch((batch) {
      for (final h in demoHoldings) {
        batch.insert(_db.goldHoldings, h);
      }
    });
  }

  /// Clear demo data
  Future<int> clearDemoData() {
    return (_db.delete(_db.goldHoldings)..where((t) => t.isDemo.equals(true))).go();
  }

  GoldHolding _mapRow(db.GoldHolding row) {
    return GoldHolding(
      id: row.id,
      dateKey: row.dateKey,
      purity: row.purity,
      grams: row.grams,
      purchasePricePerGramMinor: row.purchasePricePerGramMinor,
      makingChargesMinor: row.makingChargesMinor,
      accountId: row.accountId,
      vendor: row.vendor,
      notes: row.notes,
      isSold: row.isSold,
      soldDateKey: row.soldDateKey,
      soldPricePerGramMinor: row.soldPricePerGramMinor,
      isDemo: row.isDemo,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}

extension GoldHoldingCompanionX on GoldHolding {
  db.GoldHoldingsCompanion toCompanion() {
    return db.GoldHoldingsCompanion(
      id: id == 0 ? const Value.absent() : Value(id),
      dateKey: Value(dateKey),
      purity: Value(purity),
      grams: Value(grams),
      purchasePricePerGramMinor: Value(purchasePricePerGramMinor),
      makingChargesMinor: Value(makingChargesMinor),
      accountId: Value(accountId),
      vendor: Value(vendor),
      notes: Value(notes),
      isSold: Value(isSold),
      soldDateKey: Value(soldDateKey),
      soldPricePerGramMinor: Value(soldPricePerGramMinor),
      isDemo: Value(isDemo),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }
}