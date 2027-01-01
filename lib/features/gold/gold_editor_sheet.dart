/// Add/Edit gold holding bottom sheet.
library;

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/core/formatting/money.dart';
import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/core/widgets/amount_text.dart';
import 'package:dhan_diary/core/widgets/emoji_icon.dart';
import 'package:dhan_diary/core/widgets/snack.dart';
import 'package:dhan_diary/data/providers.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/domain/models/gold_holding.dart';
import 'package:dhan_diary/features/gold/gold_providers.dart';

/// Bottom sheet for adding/editing gold holdings
class GoldEditorSheet extends ConsumerStatefulWidget {
  final GoldHolding? holding;

  const GoldEditorSheet({super.key, this.holding});

  static Future<void> show(BuildContext context, {GoldHolding? holding}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => Padding(
        padding: MediaQuery.of(context).viewInsets,
        child: GoldEditorSheet(holding: holding),
      ),
    );
  }

  @override
  ConsumerState<GoldEditorSheet> createState() => _GoldEditorSheetState();
}

class _GoldEditorSheetState extends ConsumerState<GoldEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  final _gramsController = TextEditingController();
  final _priceController = TextEditingController();
  final _makingController = TextEditingController();
  final _vendorController = TextEditingController();
  final _notesController = TextEditingController();

  GoldPurity _purity = GoldPurity.k22;
  int _accountId = 1;
  String _dateKey = AppDate.dateKey(DateTime.now());
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.holding != null) {
      final h = widget.holding!;
      _gramsController.text = h.grams.toString();
      _priceController.text = (h.purchasePricePerGramMinor / 100)
          .toStringAsFixed(0);
      _makingController.text = (h.makingChargesMinor / 100).toStringAsFixed(0);
      _vendorController.text = h.vendor ?? '';
      _notesController.text = h.notes ?? '';
      _purity = h.purity;
      _accountId = h.accountId;
      _dateKey = h.dateKey;
    }
  }

  @override
  void dispose() {
    _gramsController.dispose();
    _priceController.dispose();
    _makingController.dispose();
    _vendorController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final t = AppStrings.of(context);
    final isEdit = widget.holding != null;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurfaceVariant.withAlpha(80),
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  Text(
                    isEdit ? t.editGoldHolding : t.addGoldHolding,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            // Form
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  children: [
                    // Date picker
                    _DatePickerField(
                      initialDateKey: _dateKey,
                      onChanged: (d) => setState(() => _dateKey = d),
                    ),
                    const SizedBox(height: 16),

                    // Purity selector
                    _PuritySelector(
                      value: _purity,
                      onChanged: (p) => setState(() => _purity = p),
                    ),
                    const SizedBox(height: 16),

                    // Grams
                    TextFormField(
                      controller: _gramsController,
                      decoration: InputDecoration(
                        labelText: t.weightGrams,
                        prefixIcon: Icon(Icons.monitor_weight_outlined),
                        helperText: t.weightHint,
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) return t.enterValidWeight;
                        final grams = double.tryParse(v);
                        if (grams == null || grams <= 0) {
                          return t.enterValidWeight;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Purchase price per gram
                    TextFormField(
                      controller: _priceController,
                      decoration: InputDecoration(
                        labelText: t.purchasePricePerGram,
                        prefixIcon: Icon(Icons.currency_rupee),
                        prefixText: '₹ ',
                        helperText: t.purchasePriceHint,
                      ),
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        if (v == null || v.isEmpty) return t.enterValidPrice;
                        final price = double.tryParse(v);
                        if (price == null || price <= 0) {
                          return t.enterValidPrice;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Making charges
                    TextFormField(
                      controller: _makingController,
                      decoration: InputDecoration(
                        labelText: t.makingChargesLabel,
                        prefixIcon: Icon(Icons.build_outlined),
                        prefixText: '₹ ',
                        helperText: t.makingChargesHint,
                      ),
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        if (v == null || v.isEmpty) return '0';
                        final val = double.tryParse(v);
                        if (val == null || val < 0) return t.enterValidPrice;
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Account picker
                    _AccountPickerField(
                      initialAccountId: _accountId,
                      onChanged: (id) => setState(() => _accountId = id),
                    ),
                    const SizedBox(height: 16),

                    // Vendor
                    TextFormField(
                      controller: _vendorController,
                      decoration: InputDecoration(
                        labelText: t.vendorJeweller,
                        prefixIcon: Icon(Icons.store_outlined),
                        helperText: t.vendorHint,
                      ),
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 16),

                    // Notes
                    TextFormField(
                      controller: _notesController,
                      decoration: InputDecoration(
                        labelText: 'Notes',
                        prefixIcon: Icon(Icons.note_outlined),
                        helperText: t.notesHintGold,
                      ),
                      maxLines: 2,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                    const SizedBox(height: 24),

                    // Preview
                    _PreviewCard(
                      purity: _purity,
                      grams: double.tryParse(_gramsController.text) ?? 0,
                      pricePerGram: double.tryParse(_priceController.text) ?? 0,
                      makingCharges:
                          double.tryParse(_makingController.text) ?? 0,
                    ),
                    const SizedBox(height: 24),

                    // Action buttons
                    Row(
                      children: [
                        if (isEdit)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isLoading ? null : _delete,
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('Delete'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: palette.danger,
                                side: BorderSide(color: palette.danger),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                            ),
                          ),
                        if (isEdit) const SizedBox(width: 12),
                        Expanded(
                          flex: isEdit ? 1 : 2,
                          child: FilledButton.icon(
                            onPressed: _isLoading ? null : _save,
                            icon: _isLoading
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.save_outlined),
                            label: Text(
                              isEdit ? 'Save changes' : 'Add holding',
                            ),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final grams = double.parse(_gramsController.text);
    final pricePerGramMinor = (double.parse(_priceController.text) * 100)
        .round();
    final makingChargesMinor = (double.parse(_makingController.text) * 100)
        .round();

    final holding = GoldHolding(
      id: widget.holding?.id ?? 0,
      dateKey: _dateKey,
      purity: _purity,
      grams: grams,
      purchasePricePerGramMinor: pricePerGramMinor,
      makingChargesMinor: makingChargesMinor,
      accountId: _accountId,
      vendor: _vendorController.text.isEmpty ? null : _vendorController.text,
      notes: _notesController.text.isEmpty ? null : _notesController.text,
      isSold: widget.holding?.isSold ?? false,
      soldDateKey: widget.holding?.soldDateKey,
      soldPricePerGramMinor: widget.holding?.soldPricePerGramMinor,
      isDemo: false,
      createdAt:
          widget.holding?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );

    try {
      if (widget.holding != null) {
        await ref.read(goldControllerProvider).updateHolding(holding);
      } else {
        await ref.read(goldControllerProvider).addHolding(holding);
      }
      if (mounted) {
        Navigator.pop(context);
        showSnack(
          ScaffoldMessenger.of(context),
          snack(widget.holding != null ? 'Holding updated' : 'Holding added'),
        );
      }
    } catch (e) {
      if (mounted) {
        showSnack(ScaffoldMessenger.of(context), snack('Error: $e'));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _delete() async {
    final palette = AppPalette.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AlertDialog(
        title: const Text('Delete holding?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: palette.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await ref.read(goldControllerProvider).deleteHolding(widget.holding!.id);
      if (mounted) {
        Navigator.pop(context);
        showSnack(ScaffoldMessenger.of(context), snack('Holding deleted'));
      }
    }
  }
}

/// Date picker field
class _DatePickerField extends StatelessWidget {
  final String initialDateKey;
  final ValueChanged<String> onChanged;

  const _DatePickerField({
    required this.initialDateKey,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final date = AppDate.parseKey(initialDateKey);

    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(2000),
          lastDate: DateTime.now(),
        );
        if (picked != null) {
          onChanged(AppDate.dateKey(picked));
        }
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Purchase date',
          prefixIcon: Icon(Icons.calendar_today_outlined),
        ),
        child: Text(
          AppDate.fmtDateShort(date),
          style: const TextStyle(fontSize: 16),
        ),
      ),
    );
  }
}

/// Purity selector chips
class _PuritySelector extends StatelessWidget {
  final GoldPurity value;
  final ValueChanged<GoldPurity> onChanged;

  const _PuritySelector({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    Color colorOf(GoldPurity p) => _purityColor(p, scheme, palette);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Purity',
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: GoldPurity.values.map((p) {
            final isSelected = p == value;
            return FilterChip(
              label: Text(_purityLabel(p)),
              selected: isSelected,
              onSelected: (_) => onChanged(p),
              selectedColor: colorOf(p).withAlpha(40),
              checkmarkColor: colorOf(p),
              labelStyle: TextStyle(
                color: isSelected ? colorOf(p) : scheme.onSurface,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
              side: BorderSide(
                color: isSelected ? colorOf(p) : scheme.outlineVariant,
                width: isSelected ? 2 : 1,
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  String _purityLabel(GoldPurity p) {
    switch (p) {
      case GoldPurity.k18:
        return '18K (75%)';
      case GoldPurity.k22:
        return '22K (91.6%)';
      case GoldPurity.k24:
        return '24K (99.9%)';
    }
  }

  Color _purityColor(GoldPurity p, ColorScheme scheme, AppPalette palette) {
    switch (p) {
      case GoldPurity.k18:
        return Color.lerp(palette.gold, scheme.onSurface, 0.45)!;
      case GoldPurity.k22:
        return Color.lerp(palette.gold, scheme.onSurface, 0.2)!;
      case GoldPurity.k24:
        return palette.gold;
    }
  }
}

/// Account picker field
class _AccountPickerField extends ConsumerWidget {
  final int initialAccountId;
  final ValueChanged<int> onChanged;

  const _AccountPickerField({
    required this.initialAccountId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(accountsOnceProvider);

    return accountsAsync.when(
      loading: () => const InputDecorator(
        decoration: InputDecoration(
          labelText: 'Source account',
          prefixIcon: Icon(Icons.account_balance_outlined),
        ),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: CircularProgressIndicator(),
          ),
        ),
      ),
      error: (e, _) => InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Source account',
          prefixIcon: Icon(Icons.account_balance_outlined),
        ),
        child: Text('Error: $e'),
      ),
      data: (accounts) {
        return DropdownButtonFormField<int>(
          initialValue: initialAccountId,
          decoration: const InputDecoration(
            labelText: 'Source account',
            prefixIcon: Icon(Icons.account_balance_outlined),
          ),
          items: accounts.map((a) {
            return DropdownMenuItem<int>(
              value: a.id,
              child: Row(
                children: [
                  EmojiIcon(a.emoji, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(a.name)),
                ],
              ),
            );
          }).toList(),
          onChanged: (v) => onChanged(v ?? initialAccountId),
        );
      },
    );
  }
}

/// Preview card showing calculated values
class _PreviewCard extends StatelessWidget {
  final GoldPurity purity;
  final double grams;
  final double pricePerGram;
  final double makingCharges;

  const _PreviewCard({
    required this.purity,
    required this.grams,
    required this.pricePerGram,
    required this.makingCharges,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final invested = (pricePerGram * grams) + makingCharges;
    final purityRate = _purityDecimal(purity);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withAlpha(80),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.primary.withAlpha(80)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Preview',
            style: TextStyle(
              color: scheme.onPrimaryContainer,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _PreviewRow(
            label:
                'Gold value (${grams}g × '
                '${Money.inr((pricePerGram * 100).round())})',
            value: pricePerGram * grams,
            scheme: scheme,
          ),
          _PreviewRow(
            label: 'Making charges',
            value: makingCharges,
            scheme: scheme,
          ),
          const Divider(height: 12),
          _PreviewRow(
            label: 'Total invested',
            value: invested,
            scheme: scheme,
            isTotal: true,
          ),
          const SizedBox(height: 8),
          Text(
            'Purity-adjusted rate: ${(purityRate * 100).toStringAsFixed(1)}% of 24K rate',
            style: TextStyle(
              color: scheme.onPrimaryContainer.withAlpha(180),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  double _purityDecimal(GoldPurity p) {
    switch (p) {
      case GoldPurity.k18:
        return 0.75;
      case GoldPurity.k22:
        return 916 / 1000;
      case GoldPurity.k24:
        return 0.999;
    }
  }
}

class _PreviewRow extends StatelessWidget {
  final String label;
  final double value;
  final ColorScheme scheme;
  final bool isTotal;

  const _PreviewRow({
    required this.label,
    required this.value,
    required this.scheme,
    this.isTotal = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: scheme.onPrimaryContainer.withAlpha(isTotal ? 255 : 180),
              fontSize: isTotal ? 14 : 12.5,
              fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          AmountText(
            (value * 100).round(),
            style: TextStyle(
              color: scheme.onPrimaryContainer,
              fontSize: isTotal ? 15 : 13,
              fontWeight: isTotal ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
