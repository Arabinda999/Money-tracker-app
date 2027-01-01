/// Automatic net-worth aggregation.
///
/// Net worth = included assets − (loan outstanding + card dues + money
/// borrowed). Cash/bank comes from account balances, gold from the gold
/// holdings, everything else from the generic `assets` table.
library;

import '../../data/db/app_database.dart';
import '../models/enums.dart';

/// Which asset groups the user chose to include.
class NetWorthSelection {
  final String preset; // liquid | total | custom
  final Set<AssetGroup> includedGroups;

  const NetWorthSelection({
    this.preset = 'total',
    this.includedGroups = all,
  });

  bool includes(AssetGroup g) => includedGroups.contains(g);

  static const all = {
    AssetGroup.goldSilver,
    AssetGroup.deposits,
    AssetGroup.market,
    AssetGroup.smallSavings,
    AssetGroup.other,
    AssetGroup.cashOther,
  };

  static const liquid = {
    AssetGroup.goldSilver,
    AssetGroup.deposits,
    AssetGroup.cashOther,
  };

  NetWorthSelection copyWith({
    String? preset,
    Set<AssetGroup>? includedGroups,
  }) =>
      NetWorthSelection(
        preset: preset ?? this.preset,
        includedGroups: includedGroups ?? this.includedGroups,
      );
}

class NetWorthAsset {
  final String label;
  final int valueMinor;
  final AssetGroup group;
  final String emoji;
  final bool isLiquid;
  const NetWorthAsset({
    required this.label,
    required this.valueMinor,
    required this.group,
    required this.emoji,
    required this.isLiquid,
  });
}

class NetWorthLiability {
  final String label;
  final int valueMinor;
  final String emoji;
  const NetWorthLiability({
    required this.label,
    required this.valueMinor,
    required this.emoji,
  });
}

class NetWorthBreakdown {
  final List<NetWorthAsset> assets;
  final List<NetWorthLiability> liabilities;

  /// Every candidate item before the include filters, for "7 of 9" chips.
  final int totalCount;

  const NetWorthBreakdown({
    required this.assets,
    required this.liabilities,
    this.totalCount = 0,
  });

  int get assetsMinor => assets.fold(0, (s, a) => s + a.valueMinor);
  int get liabilitiesMinor => liabilities.fold(0, (s, l) => s + l.valueMinor);
  int get netMinor => assetsMinor - liabilitiesMinor;

  /// Assets that could be turned into cash quickly (cash, deposits, gold).
  int get liquidMinor =>
      assets.where((a) => a.isLiquid).fold(0, (s, a) => s + a.valueMinor);

  /// Debt-to-asset ratio as a percentage (0 when there are no assets).
  double get debtToAssetPct =>
      assetsMinor <= 0 ? 0 : liabilitiesMinor / assetsMinor * 100;

  /// Liquid assets divided by liabilities (0 when there is no debt).
  double get liquidRatio =>
      liabilitiesMinor <= 0 ? 0 : liquidMinor / liabilitiesMinor;

  int get includedCount => assets.length;
}

/// Computes a [NetWorthBreakdown] from the local database.
class NetWorthService {
  final AppDatabase db;
  NetWorthService(this.db);

  Future<NetWorthBreakdown> compute({
    required int goldRatePerGramMinor,
    NetWorthSelection selection = const NetWorthSelection(),
  }) async {
    final assets = <NetWorthAsset>[];
    var totalCount = 0;

    // ---- Cash & bank from account balances ----
    final liabilities = <NetWorthLiability>[];
    if (selection.includes(AssetGroup.cashOther)) {
      final balances = await _accountBalances();
      for (final b in balances) {
        totalCount++;
        if (b.valueMinor > 0) {
          assets.add(
            NetWorthAsset(
              label: b.label,
              valueMinor: b.valueMinor,
              group: AssetGroup.cashOther,
              emoji: b.emoji,
              isLiquid: true,
            ),
          );
        } else if (b.valueMinor < 0) {
          liabilities.add(
            NetWorthLiability(
              label: b.label,
              valueMinor: b.valueMinor.abs(),
              emoji: b.emoji,
            ),
          );
        }
      }
    } else {
      totalCount += (await _accountBalances()).length;
    }

    // ---- Gold holdings (one aggregated line) ----
    final gold = await _goldValue(goldRatePerGramMinor);
    totalCount++;
    if (gold > 0 && selection.includes(AssetGroup.goldSilver)) {
      assets.add(
        NetWorthAsset(
          label: 'Gold & Silver',
          valueMinor: gold,
          group: AssetGroup.goldSilver,
          emoji: '🥇',
          isLiquid: true,
        ),
      );
    }

    // ---- Generic assets ----
    final goalLinked = await _goalLinkedAssetIds();
    final rows = await db.select(db.assets).get();
    for (final a in rows) {
      if (a.isArchived) continue;
      if (goalLinked.contains(a.id)) continue; // avoid double counting
      totalCount++;
      if (!a.includeInNetWorth) continue;
      if (!selection.includes(a.type.group)) continue;
      final liquid = a.type == AssetType.cashBank ||
          a.type == AssetType.fixedDeposit ||
          a.type == AssetType.recurringDeposit;
      if (a.currentValueMinor >= 0) {
        assets.add(
          NetWorthAsset(
            label: a.name,
            valueMinor: a.currentValueMinor,
            group: a.type.group,
            emoji: a.type.emoji,
            isLiquid: liquid,
          ),
        );
      } else {
        liabilities.add(
          NetWorthLiability(
            label: a.name,
            valueMinor: a.currentValueMinor.abs(),
            emoji: a.type.emoji,
          ),
        );
      }
    }

    // ---- Liabilities ----
    liabilities.addAll(await _loanLiabilities());
    liabilities.addAll(await _cardLiabilities());
    liabilities.addAll(await _borrowedLiabilities());

    return NetWorthBreakdown(
      assets: assets,
      liabilities: liabilities,
      totalCount: totalCount,
    );
  }

  Future<List<_NamedValue>> _accountBalances() async {
    final rows = await db.customSelect('''
      SELECT a.id AS id, a.name AS name, a.emoji AS emoji,
        a.opening_balance_minor
        + COALESCE(SUM(CASE WHEN t.kind = 1 THEN t.amount_minor ELSE 0 END), 0)
        + COALESCE(SUM(CASE WHEN t.kind = 2 AND t.to_account_id = a.id THEN t.amount_minor ELSE 0 END), 0)
        - COALESCE(SUM(CASE WHEN t.kind = 0 THEN t.amount_minor ELSE 0 END), 0)
        - COALESCE(SUM(CASE WHEN t.kind = 2 AND t.account_id = a.id THEN t.amount_minor ELSE 0 END), 0)
        AS balance
      FROM accounts a
      LEFT JOIN transactions t
        ON (t.account_id = a.id OR t.to_account_id = a.id)
        AND t.deleted_at IS NULL
      WHERE a.is_archived = 0 AND a.type != 4
      GROUP BY a.id
    ''').get();
    return [
      for (final r in rows)
        _NamedValue(
          label: r.read<String>('name'),
          emoji: r.read<String>('emoji'),
          valueMinor: r.read<int>('balance'),
        ),
    ];
  }

  Future<int> _goldValue(int ratePerGramMinor) async {
    final rows = await db.select(db.goldHoldings).get();
    var total = 0;
    for (final g in rows) {
      if (g.isSold) continue;
      final gramsMilli = (g.grams * 1000).round();
      final purityMilli = switch (g.purity) {
        GoldPurity.k18 => 750,
        GoldPurity.k22 => 916,
        GoldPurity.k24 => 999,
      };
      total += (ratePerGramMinor * gramsMilli ~/ 1000) * purityMilli ~/ 1000;
    }
    return total;
  }

  Future<Set<int>> _goalLinkedAssetIds() async {
    final rows = await db.select(db.goals).get();
    return {
      for (final g in rows)
        if (g.status == GoalStatus.active && g.linkedAssetId != null)
          g.linkedAssetId!,
    };
  }

  Future<List<NetWorthLiability>> _loanLiabilities() async {
    final rows = await db.customSelect('''
      SELECT l.name AS name,
        l.principal_minor - COALESCE(SUM(CASE WHEN i.status = 2
          THEN i.principal_part_minor + i.extra_paid_minor ELSE 0 END), 0)
          AS outstanding
      FROM loans l
      LEFT JOIN loan_installments i ON i.loan_id = l.id
      WHERE l.status = 0
      GROUP BY l.id
    ''').get();
    return [
      for (final r in rows)
        if (r.read<int>('outstanding') > 0)
          NetWorthLiability(
            label: r.read<String>('name'),
            valueMinor: r.read<int>('outstanding'),
            emoji: '🏦',
          ),
    ];
  }

  Future<List<NetWorthLiability>> _cardLiabilities() async {
    final rows = await (db.select(db.cardStatements)
          ..where((s) => s.isPaid.equals(false)))
        .get();
    final byCard = <int, int>{};
    for (final s in rows) {
      final due = s.totalDueMinor - s.paidAmountMinor;
      if (due > 0) byCard.update(s.cardId, (v) => v + due, ifAbsent: () => due);
    }
    if (byCard.isEmpty) return const [];
    final cards = await db.select(db.creditCards).get();
    final names = {for (final c in cards) c.id: c.nickname};
    return [
      for (final e in byCard.entries)
        NetWorthLiability(
          label: names[e.key] ?? 'Card',
          valueMinor: e.value,
          emoji: '💳',
        ),
    ];
  }

  Future<List<NetWorthLiability>> _borrowedLiabilities() async {
    final rows = await db.customSelect('''
      SELECT l.person_name AS name,
        l.amount_minor - COALESCE(SUM(e.amount_minor), 0) AS outstanding
      FROM person_ledger l
      LEFT JOIN person_ledger_entries e ON e.ledger_id = l.id
      WHERE l.direction = 1 AND l.is_settled = 0
      GROUP BY l.id
    ''').get();
    return [
      for (final r in rows)
        if (r.read<int>('outstanding') > 0)
          NetWorthLiability(
            label: r.read<String>('name'),
            valueMinor: r.read<int>('outstanding'),
            emoji: '🤝',
          ),
    ];
  }
}

class _NamedValue {
  final String label;
  final String emoji;
  final int valueMinor;
  const _NamedValue({
    required this.label,
    required this.emoji,
    required this.valueMinor,
  });
}
