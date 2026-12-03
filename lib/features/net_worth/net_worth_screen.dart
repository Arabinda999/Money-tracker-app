import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../settings/theme_controller.dart';
import 'net_worth_providers.dart';

/// Monthly asset/liability snapshots with a trend chart.
///
/// One snapshot per calendar month (enforced by the unique [dateKey] index);
/// re-saving a month updates it instead of duplicating.
class NetWorthScreen extends ConsumerWidget {
  const NetWorthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(netWorthSnapshotsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Net worth')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load net worth: $e'),
          ),
        ),
        data: (rows) => rows.isEmpty
            ? EmptyState(
                emoji: '📈',
                title: 'Track your wealth',
                message:
                    'Add a snapshot of your assets and liabilities each month to see your net worth grow.',
                action: FilledButton.icon(
                  onPressed: () => _openSheet(context, ref),
                  icon: const Icon(Icons.add),
                  label: const Text('Add first snapshot'),
                ),
              )
            : _NetWorthBody(rows: rows),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Snapshot'),
      ),
    );
  }
}

Future<void> _openSheet(
  BuildContext context,
  WidgetRef ref, {
  NetWorthSnapshot? editing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => _SnapshotSheet(editing: editing),
  );
}

class _NetWorthBody extends ConsumerWidget {
  final List<NetWorthSnapshot> rows;
  const _NetWorthBody({required this.rows});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        _SummaryCard(rows: rows),
        const SizedBox(height: 12),
        _TrendCard(rows: rows),
        const SizedBox(height: 18),
        SectionHeader(
          'History',
          trailing: TextButton.icon(
            onPressed: () => _openSheet(context, ref),
            icon: const Icon(Icons.add, size: 17),
            label: const Text(
              'Add',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        for (final r in rows)
          _SnapshotTile(
            snapshot: r,
            onTap: () => _openSheet(context, ref, editing: r),
          ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final List<NetWorthSnapshot> rows;
  const _SummaryCard({required this.rows});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final latest = rows.first;
    final prev = rows.length > 1 ? rows[1] : null;
    final net = latest.assetsMinor - latest.liabilitiesMinor;
    final prevNet =
        prev == null ? null : prev.assetsMinor - prev.liabilitiesMinor;
    final delta = prevNet == null ? null : net - prevNet;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Net worth',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AmountText(
                  net,
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    color: net >= 0 ? scheme.onSurface : AppColors.danger,
                  ),
                ),
                if (delta != null) ...[
                  const SizedBox(width: 10),
                  _DeltaChip(delta: delta),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    label: 'Assets',
                    value: latest.assetsMinor,
                    color: AppColors.success,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MiniStat(
                    label: 'Liabilities',
                    value: latest.liabilitiesMinor,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DeltaChip extends StatelessWidget {
  final int delta;
  const _DeltaChip({required this.delta});

  @override
  Widget build(BuildContext context) {
    final up = delta >= 0;
    final color = up ? AppColors.success : AppColors.danger;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(up ? Icons.trending_up : Icons.trending_down,
              size: 14, color: color),
          const SizedBox(width: 3),
          AmountText(
            delta,
            withSign: true,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          AmountText(
            value,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  final List<NetWorthSnapshot> rows;
  const _TrendCard({required this.rows});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Chart reads oldest → newest.
    final ascending = rows.reversed.toList();
    final values = [
      for (final r in ascending) r.assetsMinor - r.liabilitiesMinor,
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Trend',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 132,
              width: double.infinity,
              child: values.length < 2
                  ? Center(
                      child: Text(
                        'Add another month to see the trend',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12.5,
                        ),
                      ),
                    )
                  : CustomPaint(
                      painter: _TrendPainter(
                        values: values,
                        line: scheme.primary,
                        fill: scheme.primary,
                      ),
                    ),
            ),
            if (values.length >= 2) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    AppDate.fmtMonthYear(AppDate.parseKey(ascending.first.dateKey)),
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 11),
                  ),
                  Text(
                    AppDate.fmtMonthYear(AppDate.parseKey(ascending.last.dateKey)),
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 11),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  final List<int> values; // oldest → newest
  final Color line;
  final Color fill;
  const _TrendPainter({
    required this.values,
    required this.line,
    required this.fill,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final span = (maxV - minV) == 0 ? 1.0 : (maxV - minV).toDouble();
    final dx = size.width / (values.length - 1);
    const pad = 6.0;
    final usableH = size.height - pad * 2;

    final points = <Offset>[
      for (var i = 0; i < values.length; i++)
        Offset(
          i * dx,
          size.height - pad - ((values[i] - minV) / span) * usableH,
        ),
    ];

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }

    final fillPath = Path.from(path)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [fill.withValues(alpha: 0.32), fill.withValues(alpha: 0.02)],
      ).createShader(Offset.zero & size);
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    final dotPaint = Paint()..color = line;
    for (final p in points) {
      canvas.drawCircle(p, 3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.values != values || old.line != line || old.fill != fill;
}

class _SnapshotTile extends ConsumerWidget {
  final NetWorthSnapshot snapshot;
  final VoidCallback onTap;
  const _SnapshotTile({required this.snapshot, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final net = snapshot.assetsMinor - snapshot.liabilitiesMinor;
    final assetsStr =
        privacy ? '₹••••' : Money.inr(snapshot.assetsMinor);
    final liabilitiesStr =
        privacy ? '₹••••' : Money.inr(snapshot.liabilitiesMinor);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Icon(Icons.account_balance_wallet_outlined,
              size: 20, color: scheme.onPrimaryContainer),
        ),
        title: Text(
          AppDate.fmtMonthYear(AppDate.parseKey(snapshot.dateKey)),
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
        ),
        subtitle: Text(
          'Assets $assetsStr • Liabilities $liabilitiesStr',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5),
        ),
        trailing: AmountText(
          net,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14.5,
            color: net >= 0 ? scheme.onSurface : AppColors.danger,
          ),
        ),
      ),
    );
  }
}

class _SnapshotSheet extends ConsumerStatefulWidget {
  final NetWorthSnapshot? editing;
  const _SnapshotSheet({this.editing});

  @override
  ConsumerState<_SnapshotSheet> createState() => _SnapshotSheetState();
}

class _SnapshotSheetState extends ConsumerState<_SnapshotSheet> {
  late DateTime _date;
  late final TextEditingController _assetsCtrl;
  late final TextEditingController _liabilitiesCtrl;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _date = e == null ? DateTime.now() : AppDate.parseKey(e.dateKey);
    _assetsCtrl = TextEditingController(
      text: e == null ? '' : Money.inr(e.assetsMinor, withSymbol: false),
    );
    _liabilitiesCtrl = TextEditingController(
      text: e == null ? '' : Money.inr(e.liabilitiesMinor, withSymbol: false),
    );
  }

  @override
  void dispose() {
    _assetsCtrl.dispose();
    _liabilitiesCtrl.dispose();
    super.dispose();
  }

  int get _assets => Money.parse(_assetsCtrl.text);
  int get _liabilities => Money.parse(_liabilitiesCtrl.text);
  bool get _canSave => _assets > 0 || _liabilities > 0;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final repo = ref.read(netWorthRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await repo.upsert(
      dateKey: AppDate.dateKey(_date),
      assetsMinor: _assets,
      liabilitiesMinor: _liabilities,
    );
    nav.pop();
    showSnack(messenger, snack(_isEdit ? 'Snapshot updated' : 'Snapshot saved'));
  }

  Future<void> _delete() async {
    final e = widget.editing;
    if (e == null) return;
    final repo = ref.read(netWorthRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await repo.deleteById(e.id);
    nav.pop();
    showSnack(
      messenger,
      snack(
        'Snapshot deleted',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.restore(e),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit ? 'Edit snapshot' : 'Add snapshot',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                if (_isEdit)
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: AppColors.danger),
                  ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.event_outlined, color: scheme.primary),
              title: const Text('Month'),
              subtitle: Text(AppDate.fmtMonthYear(_date)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickDate,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _assetsCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Assets',
                prefixText: '₹ ',
                helperText: 'Cash, bank, investments, gold, property…',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _liabilitiesCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Liabilities',
                prefixText: '₹ ',
                helperText: 'Loans, card dues, borrowed money…',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Text(
                    'Net worth',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  AmountText(
                    _assets - _liabilities,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _canSave ? _save : null,
              child: Text(_isEdit ? 'Save changes' : 'Save snapshot'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
