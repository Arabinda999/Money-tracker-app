import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/report_math.dart';
import '../../domain/services/natural_query.dart';
import '../quick_entry/quick_entry_sheet.dart';
import 'report_widgets.dart';
import 'reports_providers.dart';

/// Full-screen search over every transaction, grouped by month.
///
/// Filters client-side over the report rows (personal scale), supports a year
/// chip and taps through to the same edit sheet as the rest of the app.
class ReportSearchScreen extends ConsumerStatefulWidget {
  const ReportSearchScreen({super.key});

  @override
  ConsumerState<ReportSearchScreen> createState() =>
      _ReportSearchScreenState();
}

class _ReportSearchScreenState extends ConsumerState<ReportSearchScreen> {
  final _queryCtrl = TextEditingController();
  String _query = '';
  int? _year;

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rowsAsync = ref.watch(reportSearchRowsProvider);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: TextField(
            controller: _queryCtrl,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: (v) => setState(() => _query = v),
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500),
            decoration: InputDecoration(
              hintText: 'Merchant, note, amount…',
              isDense: true,
              filled: true,
              fillColor: scheme.surfaceContainerHigh,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded, size: 19),
                      onPressed: () {
                        _queryCtrl.clear();
                        setState(() => _query = '');
                      },
                    ),
              suffixIconConstraints:
                  const BoxConstraints(minWidth: 40, minHeight: 40),
            ),
          ),
        ),
      ),
      body: rowsAsync.when(
        loading: () => const ReportSkeleton(),
        error: (e, _) => ReportError(error: e),
        data: (rows) {
          final years = _yearsOf(rows).toList();
          if (_year != null && !years.contains(_year)) years.add(_year!);
          years.sort((a, b) => b.compareTo(a));

          final nq = NaturalQueryParser.parse(_query, now: DateTime.now());
          final active = _query.trim().isNotEmpty || _year != null;
          final filtered = active ? _filter(rows, nq) : const <TxWithRefs>[];
          final groups = active
              ? groupSearchResults(filtered)
              : const <SearchMonthGroup>[];

          return Column(
            children: [
              if (nq.hasStructured) _ParsedChips(query: nq),
              if (years.isNotEmpty)
                SizedBox(
                  height: 46,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6, top: 6, bottom: 6),
                        child: ChoiceChip(
                          label: Text(AppStrings.of(context).text('allYears')),
                          selected: _year == null,
                          visualDensity: VisualDensity.compact,
                          labelStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) => setState(() => _year = null),
                        ),
                      ),
                      for (final y in years)
                        Padding(
                          padding:
                              const EdgeInsets.only(right: 6, top: 6, bottom: 6),
                          child: ChoiceChip(
                            label: Text('$y'),
                            selected: _year == y,
                            visualDensity: VisualDensity.compact,
                            labelStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (sel) =>
                                setState(() => _year = sel ? y : null),
                          ),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: !active
                    ? _SearchPrompt()
                    : filtered.isEmpty
                        ? _NoMatches(
                            query: _query.trim(),
                            year: _year,
                            onClear: () {
                              _queryCtrl.clear();
                              setState(() {
                                _query = '';
                                _year = null;
                              });
                            },
                          )
                        : _ResultsList(
                            rows: filtered,
                            groups: groups,
                          ),
              ),
            ],
          );
        },
      ),
    );
  }

  Set<int> _yearsOf(List<TxWithRefs> rows) {
    return {
      for (final r in rows) int.parse(r.tx.dateKey.substring(0, 4)),
    };
  }

  List<TxWithRefs> _filter(List<TxWithRefs> rows, NaturalQuery nq) {
    return [
      for (final r in rows)
        if ((_year == null || r.tx.dateKey.startsWith('$_year-')) &&
            _matchesNatural(r, nq))
          r,
    ];
  }

  bool _matchesNatural(TxWithRefs row, NaturalQuery nq) {
    final tx = row.tx;
    if (nq.kind != null && tx.kind != nq.kind) return false;
    if (nq.startKey != null && tx.dateKey.compareTo(nq.startKey!) < 0) {
      return false;
    }
    if (nq.endKey != null && tx.dateKey.compareTo(nq.endKey!) >= 0) {
      return false;
    }
    if (nq.minMinor != null && tx.amountMinor < nq.minMinor!) return false;
    if (nq.maxMinor != null && tx.amountMinor > nq.maxMinor!) return false;
    if (nq.text.isNotEmpty && !_matchesText(row, nq.text)) return false;
    return true;
  }

  bool _matchesText(TxWithRefs row, List<String> tokens) {
    if (tokens.isEmpty) return true;
    final tx = row.tx;
    final date = AppDate.parseKey(tx.dateKey);
    final haystack = [
      tx.merchant ?? '',
      tx.note ?? '',
      row.category?.name ?? '',
      row.account?.name ?? '',
      switch (tx.kind) {
        TxKind.expense => 'expense',
        TxKind.income => 'income',
        TxKind.transfer => 'transfer',
      },
      tx.dateKey,
      AppDate.fmtDate(date),
      AppDate.fmtWeekday(date),
      Money.inr(tx.amountMinor),
      Money.inr(tx.amountMinor, decimals: true),
      (tx.amountMinor / Money.paisePerRupee).toStringAsFixed(2), // raw-money-ok: search token, not display
      (tx.amountMinor / Money.paisePerRupee).toStringAsFixed(0), // raw-money-ok: search token, not display
      tx.currency,
    ].join(' ').toLowerCase();
    return tokens.every(haystack.contains);
  }
}

class _ResultsList extends StatelessWidget {
  final List<TxWithRefs> rows;
  final List<SearchMonthGroup> groups;
  const _ResultsList({required this.rows, required this.groups});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final spent = rows
        .where((r) => r.tx.kind == TxKind.expense)
        .fold<int>(0, (sum, r) => sum + r.tx.amountMinor);
    final income = rows
        .where((r) => r.tx.kind == TxKind.income)
        .fold<int>(0, (sum, r) => sum + r.tx.amountMinor);

    // Flatten groups into headers + rows for a lazy list.
    final items = <Object>[];
    for (final g in groups) {
      items.add(g);
      items.addAll(g.rows);
    }

    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${rows.length} ${rows.length == 1 ? 'match' : 'matches'} '
                  'in ${groups.length} ${groups.length == 1 ? 'month' : 'months'}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (spent > 0)
                AmountText(
                  spent,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (spent > 0 && income > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    '·',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              if (income > 0)
                AmountText(
                  income,
                  withSign: true,
                  style: const TextStyle(
                    color: AppColors.success,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              if (item is SearchMonthGroup) {
                return _MonthHeading(group: item);
              }
              final row = item as TxWithRefs;
              return ReportTxTile(
                item: row,
                onTap: () => QuickEntrySheet.show(context, editing: row),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MonthHeading extends StatelessWidget {
  final SearchMonthGroup group;
  const _MonthHeading({required this.group});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 2),
      child: Row(
        children: [
          Text(
            AppDate.fmtMonthYear(group.month),
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${group.count}',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          if (group.spentMinor > 0)
            AmountText(
              group.spentMinor,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

class _ParsedChips extends StatelessWidget {
  final NaturalQuery query;
  const _ParsedChips({required this.query});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final label in query.chips)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 12,
                      color: scheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SearchPrompt extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.manage_search_rounded,
                size: 38,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Search every transaction',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Ask in plain English — "swiggy last month", "rent > 5000", '
              '"food expenses in march", "income this year". Or just type a '
              'merchant, category, amount or date. Tap any row to edit it.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoMatches extends StatelessWidget {
  final String query;
  final int? year;
  final VoidCallback onClear;
  const _NoMatches({
    required this.query,
    required this.year,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final what = query.isEmpty
        ? 'in $year'
        : year == null
            ? 'for “$query”'
            : 'for “$query” in $year';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 44,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'No matches $what',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'Try a shorter word, an amount, a year, or a natural phrase '
              'like "rent > 5000".',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: onClear,
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: Text(AppStrings.of(context).text('clearFilters')),
            ),
          ],
        ),
      ),
    );
  }
}
