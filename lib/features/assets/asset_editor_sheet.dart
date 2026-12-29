import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/calc/calc.dart';
import '../../core/formatting/app_date.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../doc_import/attachment_store.dart';
import '../doc_import/doc_models.dart';
import '../doc_import/doc_scan_sheet.dart';

/// Add / edit any Wealth Hub asset. One screen: pick a category, fill the
/// numbers, watch the live calculation preview update.
class AssetEditorSheet extends ConsumerStatefulWidget {
  final Asset? editing;
  final AssetType? initialType;

  const AssetEditorSheet({super.key, this.editing, this.initialType});

  static Future<void> show(
    BuildContext context, {
    Asset? editing,
    AssetType? initialType,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) =>
          AssetEditorSheet(editing: editing, initialType: initialType),
    );
  }

  @override
  ConsumerState<AssetEditorSheet> createState() => AssetEditorSheetState();
}

class AssetEditorSheetState extends ConsumerState<AssetEditorSheet> {
  Future<void> testSave() => _save();

  late AssetType _type;
  final _name = TextEditingController();
  final _invested = TextEditingController();
  final _current = TextEditingController();
  final _rate = TextEditingController(text: '7');
  final _tenure = TextEditingController(text: '12');
  final _monthly = TextEditingController();
  final _units = TextEditingController();
  final _notes = TextEditingController();
  DateTime _start = DateTime.now();
  DateTime? _maturity;
  bool _includeInNetWorth = true;
  bool _reminder = false;
  bool _saving = false;
  StoredAttachment? _pendingAttachment;

  /// Fills the form from a confirmed OCR review. Save is still a separate tap.
  Future<void> _scanDocument() async {
    await DocumentScanSheet.show(
      context,
      target: DocTarget.asset,
      onConfirmed: (outcome) async {
        final d = outcome.asset;
        if (d == null || !mounted) return;
        setState(() {
          if (d.name != null && d.name!.isNotEmpty) _name.text = d.name!;
          if (d.type != null) _type = d.type!;
          if (d.investedMinor != null) {
            _invested.text = _rupeeText(d.investedMinor!);
          }
          if (d.currentValueMinor != null) {
            _current.text = _rupeeText(d.currentValueMinor!);
          }
          if (d.annualRatePct != null) {
            _rate.text = d.annualRatePct!.toStringAsFixed(
              d.annualRatePct! % 1 == 0 ? 0 : 2,
            );
          }
          if (d.tenureMonths != null) _tenure.text = '${d.tenureMonths}';
          if (d.monthlyInstallmentMinor != null) {
            _monthly.text = _rupeeText(d.monthlyInstallmentMinor!);
          }
          if (d.units != null) _units.text = d.units!.toString();
          if (d.startDate != null) _start = d.startDate!;
          if (d.maturityDate != null) _maturity = d.maturityDate!;
          if (d.notes != null && d.notes!.isNotEmpty) {
            _notes.text = d.notes!;
          }
          _pendingAttachment = outcome.attachment;
        });
        if (mounted) {
          showSnack(
            ScaffoldMessenger.of(context),
            snack('Details filled from the document — check and save'),
          );
        }
      },
    );
  }

  Future<void> _saveAttachment(int assetId) async {
    final attachment = _pendingAttachment;
    if (attachment == null) return;
    final db = ref.read(dbProvider);
    await db
        .into(db.attachments)
        .insert(
          AttachmentsCompanion.insert(
            assetId: Value(assetId),
            filePath: attachment.path,
            kind: const Value(3),
            label: const Value('Scanned asset document'),
            mimeType: Value(attachment.mimeType),
            byteSize: Value(attachment.byteSize),
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    _pendingAttachment = null;
  }

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _type = e.type;
      _name.text = e.name;
      _invested.text = _rupeeText(e.investedMinor);
      _current.text = _rupeeText(e.currentValueMinor);
      _rate.text = e.annualRatePct.toStringAsFixed(
        e.annualRatePct % 1 == 0 ? 0 : 1,
      );
      if (e.tenureMonths != null) _tenure.text = '${e.tenureMonths}';
      if (e.monthlyInstallmentMinor > 0) {
        _monthly.text = _rupeeText(e.monthlyInstallmentMinor);
      }
      if (e.units != null) _units.text = '${e.units}';
      _notes.text = e.notes ?? '';
      _start = DateTime.tryParse(e.startDateKey) ?? DateTime.now();
      _maturity = e.maturityDateKey == null
          ? null
          : DateTime.tryParse(e.maturityDateKey!);
      _includeInNetWorth = e.includeInNetWorth;
      _reminder = e.reminderEnabled;
    } else {
      _type = widget.initialType ?? AssetType.fixedDeposit;
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _invested,
      _current,
      _rate,
      _tenure,
      _monthly,
      _units,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _investedMinor => _parseRupees(_invested.text) ?? 0;
  int get _currentMinor => _parseRupees(_current.text) ?? 0;
  int get _monthlyMinor => _parseRupees(_monthly.text) ?? 0;
  double get _ratePct => double.tryParse(_rate.text.trim()) ?? 0;
  int get _months => int.tryParse(_tenure.text.trim()) ?? 0;

  bool get _isDeposit =>
      _type == AssetType.fixedDeposit || _type == AssetType.recurringDeposit;

  /// What the calculator suggests the asset is worth today / at maturity.
  int? get _suggestedValue {
    if (_type == AssetType.fixedDeposit && _investedMinor > 0 && _months > 0) {
      return Interest.compoundMaturityMinor(
        principalMinor: _investedMinor,
        annualRatePct: _ratePct,
        years: _months / 12,
        compounding: Compounding.quarterly,
      );
    }
    if (_type == AssetType.recurringDeposit &&
        _monthlyMinor > 0 &&
        _months > 0) {
      return Interest.rdMaturityMinor(
        monthlyInstallmentMinor: _monthlyMinor,
        annualRatePct: _ratePct,
        months: _months,
      );
    }
    if ((_type == AssetType.stocks ||
            _type == AssetType.mutualFund ||
            _type == AssetType.crypto) &&
        _investedMinor > 0 &&
        _ratePct != 0) {
      return Interest.compoundMaturityMinor(
        principalMinor: _investedMinor,
        annualRatePct: _ratePct,
        years: 1,
        compounding: Compounding.yearly,
      );
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      showSnack(ScaffoldMessenger.of(context), snack('Give this asset a name'));
      return;
    }
    if (_investedMinor <= 0 && _currentMinor <= 0) {
      showSnack(
        ScaffoldMessenger.of(context),
        snack('Enter the amount you put in or its current value'),
      );
      return;
    }
    setState(() => _saving = true);
    final repo = ref.read(assetRepoProvider);
    final now = DateTime.now().millisecondsSinceEpoch;
    final current = _currentMinor > 0 ? _currentMinor : (_suggestedValue ?? 0);
    try {
      if (widget.editing != null) {
        await repo.update(
          widget.editing!.copyWith(
            name: _name.text.trim(),
            type: _type,
            investedMinor: _investedMinor,
            currentValueMinor: current,
            startDateKey: AppDate.dateKey(_start),
            maturityDateKey: Value(
              _maturity == null ? null : AppDate.dateKey(_maturity!),
            ),
            annualRatePct: _ratePct,
            tenureMonths: Value(_months <= 0 ? null : _months),
            monthlyInstallmentMinor: _monthlyMinor,
            units: Value(double.tryParse(_units.text.trim())),
            notes: Value(
              _notes.text.trim().isEmpty ? null : _notes.text.trim(),
            ),
            includeInNetWorth: _includeInNetWorth,
            reminderEnabled: _reminder,
            updatedAt: now,
          ),
        );
        await _saveAttachment(widget.editing!.id);
      } else {
        final assetId = await repo.insert(
          AssetsCompanion.insert(
            name: _name.text.trim(),
            type: _type,
            investedMinor: Value(_investedMinor),
            currentValueMinor: Value(current),
            startDateKey: AppDate.dateKey(_start),
            maturityDateKey: Value(
              _maturity == null ? null : AppDate.dateKey(_maturity!),
            ),
            annualRatePct: Value(_ratePct),
            tenureMonths: Value(_months <= 0 ? null : _months),
            monthlyInstallmentMinor: Value(_monthlyMinor),
            units: Value(double.tryParse(_units.text.trim())),
            notes: Value(
              _notes.text.trim().isEmpty ? null : _notes.text.trim(),
            ),
            includeInNetWorth: Value(_includeInNetWorth),
            reminderEnabled: Value(_reminder),
            createdAt: now,
            updatedAt: now,
          ),
        );
        await _saveAttachment(assetId);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      showSnack(ScaffoldMessenger.of(context), snack('Failed to save: $e'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final suggested = _suggestedValue;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.92,
        maxChildSize: 0.96,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.editing == null ? 'Add asset' : 'Edit asset',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: const Icon(Icons.document_scanner_outlined),
                title: const Text('Scan a receipt or statement'),
                subtitle: const Text(
                  'Gold bill, FD/RD, PPF, SGB, mutual fund or policy — read '
                  'on this phone',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _scanDocument,
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in AssetType.values)
                  ChoiceChip(
                    avatar: EmojiIcon(t.emoji, size: 16),
                    label: Text(
                      t.label,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    selected: _type == t,
                    onSelected: (_) => setState(() => _type = t),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. ${_type.label} at SBI',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _invested,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Invested',
                      prefixText: '₹ ',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _current,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Current value',
                      prefixText: '₹ ',
                      helperText: suggested == null
                          ? null
                          : 'Calc: ${_rupees(suggested)}',
                      helperMaxLines: 1,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            if (suggested != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () =>
                      setState(() => _current.text = _rupeeText(suggested)),
                  icon: const Icon(Icons.calculate_outlined, size: 16),
                  label: Text('Use calculated ${_rupees(suggested)}'),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _start,
                        firstDate: DateTime(1980),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) setState(() => _start = picked);
                    },
                    icon: const Icon(Icons.event_outlined, size: 17),
                    label: Text('Start ${AppDate.fmtDateShort(_start)}'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate:
                            _maturity ??
                            DateTime.now().add(const Duration(days: 365)),
                        firstDate: _start,
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setState(() {
                          _maturity = picked;
                          final months =
                              (picked.year - _start.year) * 12 +
                              picked.month -
                              _start.month;
                          if (months > 0) _tenure.text = '$months';
                        });
                      }
                    },
                    icon: const Icon(Icons.flag_outlined, size: 17),
                    label: Text(
                      _maturity == null
                          ? 'Maturity'
                          : AppDate.fmtDateShort(_maturity!),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_isDeposit ||
                _type == AssetType.stocks ||
                _type == AssetType.mutualFund) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _rate,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Return % p.a.',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _tenure,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Tenure (months)',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              if (_type == AssetType.recurringDeposit) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _monthly,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Monthly instalment',
                    prefixText: '₹ ',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ],
            if (_type == AssetType.stocks ||
                _type == AssetType.mutualFund ||
                _type == AssetType.crypto ||
                _type == AssetType.sgb) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _units,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Units / quantity (optional)',
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Bank, folio, locker, anything useful',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('Include in net worth'),
              value: _includeInNetWorth,
              onChanged: (v) => setState(() => _includeInNetWorth = v),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('Remind me at maturity / renewal'),
              value: _reminder,
              onChanged: (v) => setState(() => _reminder = v),
            ),
            if (suggested != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Live calculation',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _type == AssetType.recurringDeposit
                          ? '₹${_rupees(_monthlyMinor)} × $_months months at '
                                '${_ratePct.toStringAsFixed(1)}% → '
                                '${_rupees(suggested)}'
                          : '${_rupees(_investedMinor)} at '
                                '${_ratePct.toStringAsFixed(1)}% for $_months '
                                'months → ${_rupees(suggested)}',
                      style: const TextStyle(fontSize: 12.5, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving
                  ? null
                  : () async {
                      await _save();
                    },
              style: FilledButton.styleFrom(
                minimumSize: Size(double.infinity, 56),
              ),
              child: Text(
                widget.editing == null ? 'Add asset' : 'Save changes',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _rupees(int minor) => '₹${(minor / 100).round()}';

String _rupeeText(int minor) =>
    (minor / 100).toStringAsFixed(minor % 100 == 0 ? 0 : 2);

int? _parseRupees(String raw) {
  final v = double.tryParse(raw.replaceAll(',', '').trim());
  if (v == null || v < 0) return null;
  return (v * 100).round();
}
