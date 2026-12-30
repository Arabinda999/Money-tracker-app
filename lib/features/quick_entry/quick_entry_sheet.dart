// New redesigned Quick Add sheet
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/snack.dart';
import '../../core/widgets/animations/shimmer_skeleton.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import '../../domain/services/merchant_learning.dart';
import '../../domain/services/smart_suggest.dart';
import 'quick_entry_providers.dart';
import '../voice_entry/voice_entry_sheet.dart';
import '../sms_capture/transaction_text_import.dart';

/// Prefill data for Quick Entry sheet (used by SMS capture, voice entry, GST scanner)
class QuickEntryPrefill {
  final int amountMinor;
  final TxKind kind;
  final String? note;
  final DateTime? date;
  final DataSource? source;
  final int? suggestedCategoryId;

  const QuickEntryPrefill({
    required this.amountMinor,
    required this.kind,
    this.note,
    this.date,
    this.source,
    this.suggestedCategoryId,
  });
}

/// Quick entry mode determines which fields are shown and how the save works.
enum QuickEntryMode { expense, income, transfer, loan, card }

/// String labels for each mode
final Map<QuickEntryMode, String> quickEntryModeLabels = {
  QuickEntryMode.expense: 'expense',
  QuickEntryMode.income: 'income',
  QuickEntryMode.transfer: 'transfer',
  QuickEntryMode.loan: 'loan',
  QuickEntryMode.card: 'card',
};

/// Gets the [TxKind] for a given [QuickEntryMode]
TxKind txKindFromQuickEntryMode(QuickEntryMode mode) {
  switch (mode) {
    case QuickEntryMode.expense:
      return TxKind.expense;
    case QuickEntryMode.income:
      return TxKind.income;
    case QuickEntryMode.transfer:
      return TxKind.transfer;
    case QuickEntryMode.loan:
      return TxKind.expense;
    case QuickEntryMode.card:
      return TxKind.expense;
  }
}

/// Gets the [QuickEntryMode] for a given [TxKind]
QuickEntryMode quickEntryModeFromTxKind(TxKind kind) {
  switch (kind) {
    case TxKind.expense:
      return QuickEntryMode.expense;
    case TxKind.income:
      return QuickEntryMode.income;
    case TxKind.transfer:
      return QuickEntryMode.transfer;
    default:
      return QuickEntryMode.expense;
  }
}

/// Gets the format key prefix for the save success message for a given [QuickEntryMode]
String quickEntryModeSaveFormat(QuickEntryMode mode) {
  switch (mode) {
    case QuickEntryMode.expense:
      return 'saveExpense';
    case QuickEntryMode.income:
      return 'saveIncome';
    case QuickEntryMode.transfer:
      return 'saveTransfer';
    case QuickEntryMode.loan:
      return 'saveLoan';
    case QuickEntryMode.card:
      return 'saveCard';
  }
}

/// Step-by-step Quick Add flow with system keyboard
class QuickEntrySheet extends ConsumerStatefulWidget {
  final TxWithRefs? editing;
  final QuickEntryPrefill? prefill;
  final QuickEntryMode? initialMode;
  final TxKind? initialKind;
  final VoidCallback? onSaved;

  const QuickEntrySheet({
    super.key,
    this.editing,
    this.prefill,
    this.initialMode,
    this.initialKind,
    this.onSaved,
  });

  static Future<void> show(
    BuildContext context, {
    TxWithRefs? editing,
    QuickEntryPrefill? prefill,
    QuickEntryMode? initialMode,
    TxKind? initialKind,
    VoidCallback? onSaved,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => QuickEntrySheet(
        editing: editing,
        prefill: prefill,
        initialMode: initialMode,
        initialKind: initialKind,
        onSaved: onSaved,
      ),
    );
  }

  @override
  ConsumerState<QuickEntrySheet> createState() => _QuickEntrySheetState();
}

class _QuickEntrySheetState extends ConsumerState<QuickEntrySheet>
    with TickerProviderStateMixin {
  // Step enum for step-by-step flow
  late int _currentStep = 0;
  static const _totalSteps = 5; // Amount -> Category -> Account -> Note -> Save

  // Form data
  int _amountMinor = 0;
  QuickEntryMode _mode = QuickEntryMode.expense;
  
  TxKind get _kind => txKindFromQuickEntryMode(_mode);
  set _kind(TxKind k) => _mode = quickEntryModeFromTxKind(k);

  int? _categoryId;
  int? _accountId;
  int? _loanId;
  int? _cardId;
  LoanWizardData? _loanWizardData;
  CardWizardData? _cardWizardData;
  DateTime _date = DateTime.now();
  final _noteController = TextEditingController();
  final _amountController = TextEditingController();

  // Animation controllers
  late final AnimationController _stepController;
  late final AnimationController _successController;
  late final Animation<double> _successScale;

  // Saving guard against double-taps
  bool _saving = false;

  // Last-used-account loading skeleton
  bool _accountLoading = true;

  // Template data
  List<QuickRepeat> _templates = [];
  bool _showSuccess = false;
  Timer? _successTimer;

  @override
  void initState() {
    super.initState();
    _stepController = AnimationController(
      duration: AppMotion.standard,
      vsync: this,
    );
    _successController = AnimationController(
      duration: AppMotion.standard,
      vsync: this,
    );
    _successScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _successController, curve: Curves.elasticOut),
    );
    _stepController.forward();
    _loadTemplates();
    _setDefaultAccount();
    _applyPrefillOrEdit();
  }

  @override
  void dispose() {
    _stepController.dispose();
    _successController.dispose();
    _noteController.dispose();
    _amountController.dispose();
    _successTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadTemplates() async {
    final repeats = await ref.read(quickRepeatsProvider.future);
    if (mounted) setState(() => _templates = repeats);
  }

  Future<void> _setDefaultAccount() async {
    final accounts = (ref.read(accountsProvider).value ?? const <Account>[])
        .where((a) => !a.isArchived)
        .toList();
    if (accounts.isNotEmpty && _accountId == null) {
      final last = await ref.read(lastUsedAccountIdProvider.future);
      if (mounted) {
        setState(() {
          _accountId = (last != null && accounts.any((a) => a.id == last))
              ? last
              : accounts.first.id;
        });
      }
    }
    if (mounted) {
      setState(() => _accountLoading = false);
    }
  }

  void _applyPrefillOrEdit() {
    if (widget.prefill != null) {
      final p = widget.prefill!;
      _amountMinor = p.amountMinor;
      _mode = quickEntryModeFromTxKind(p.kind);
      _noteController.text = p.note ?? '';
      if (p.date != null) {
        _date = p.date!;
      }
      if (p.suggestedCategoryId != null) {
        _categoryId = p.suggestedCategoryId;
      }
      _currentStep = _amountMinor > 0 ? 1 : 0; // Skip amount step if prefilled
    } else if (widget.editing != null) {
      final tx = widget.editing!.tx;
      final cat = widget.editing!.category;
      final acc = widget.editing!.account;
      _amountMinor = tx.amountMinor;
      _mode = quickEntryModeFromTxKind(tx.kind);
      _categoryId = cat?.id;
      _accountId = acc?.id;
      _loanId = tx.loanId;
      _cardId = tx.cardId;
      _date = DateTime.fromMillisecondsSinceEpoch(tx.occurredAt);
      _noteController.text = tx.note ?? '';
      _currentStep = 4; // Go directly to review step for editing
    }
    if (widget.initialMode != null) {
      _mode = widget.initialMode!;
    } else if (widget.initialKind != null) {
      _mode = quickEntryModeFromTxKind(widget.initialKind!);
    }
    _amountController.text = _amountText(_amountMinor);

  // --- Loan wizard complete handler ---
  void _onLoanWizardComplete(LoanWizardData data) async {
    // Insert the new loan into the database
    final loanRepo = ref.read(loanRepoProvider);
    final loanId = await loanRepo.insert(
      LoanCompanion.insert(
        type: data.loanType,
        rateKind: data.rateKind,
        ratePct: data.ratePct,
        tenureMonths: data.tenureMonths,
        firstEmiDate: data.firstEmiDate,
        payFromAccountId: data.payFromAccountId,
        processingFee: data.processingFee,
        insuranceFee: data.insuranceFee,
        otherCharges: data.otherCharges,
        source: DataSource.manual,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    HapticFeedback.mediumImpact();
    if (mounted) {
      setState(() {
        _loanId = loanId;
        _loanWizardData = data;
      });
    }
    _nextStep();
  }

  // --- Card wizard complete handler ---
  void _onCardWizardComplete(CardWizardData data) async {
    // Insert the new card into the database
    final cardRepo = ref.read(cardRepoProvider);
    final cardId = await cardRepo.insert(
      CreditCardCompanion.insert(
        nickname: data.nickname,
        bank: data.bank,
        last4: data.last4,
        limit: data.limit,
        statementDay: data.statementDay,
        dueDay: data.dueDay,
        interestRate: data.interestRate,
        annualFee: data.annualFee,
        gstPct: data.gstPct,
        annualFeeWaiver: data.annualFeeWaiver,
        source: DataSource.manual,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    HapticFeedback.mediumImpact();
    if (mounted) {
      setState(() {
        _cardId = cardId;
        _cardWizardData = data;
      });
    }
    _nextStep();
  }

  /// Plain editable amount text: "125" for whole rupees, "125.50" otherwise.
  static String _amountText(int minor) {
    if (minor <= 0) return '';
    final rupees = minor ~/ 100;
    final paise = minor % 100;
    return paise == 0
        ? '$rupees'
        : '$rupees.${paise.toString().padLeft(2, '0')}';
  }

  /// Chip tap sets the amount; long-press adds to the current amount.
  void _applyChipAmount(int rupees, {required bool add}) {
    final delta = rupees * 100;
    final next = add ? _amountMinor + delta : delta;
    HapticFeedback.selectionClick();
    setState(() => _amountMinor = next);
    _amountController.value = TextEditingValue(
      text: _amountText(next),
      selection: TextSelection.collapsed(offset: _amountText(next).length),
    );
  }

  void _nextStep() {
    if (_currentStep < _totalSteps - 1) {
      HapticFeedback.selectionClick();
      _stepController.reset();
      setState(() => _currentStep++);
      _stepController.forward();
    }
  }

  void _previousStep() {
    if (_currentStep > 0) {
      HapticFeedback.selectionClick();
      _stepController.reset();
      setState(() => _currentStep--);
      _stepController.forward();
    }
  }

  void _onAmountChanged(String value) {
    final parsed = double.tryParse(value);
    if (parsed != null) {
      setState(() => _amountMinor = (parsed * 100).round());
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_amountMinor <= 0 || _categoryId == null || _accountId == null) return;

    HapticFeedback.mediumImpact();
    _saving = true;
    final repo = ref.read(transactionRepoProvider);
    final learning = ref.read(merchantLearningProvider);
    final now = DateTime.now();
    final d = DateTime(
      _date.year,
      _date.month,
      _date.day,
      now.hour,
      now.minute,
    );
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final note = _noteController.text.trim().isEmpty
        ? null
        : _noteController.text.trim();

    // Learn from correction
    final (learnKey, learnCategoryId) = _learnTarget(note);
    if (learnKey != null && learnCategoryId != null) {
      unawaited(learning.record(learnKey, learnCategoryId));
    }

    final source = widget.prefill?.source ?? DataSource.manual;

    try {
      final id = await repo.insert(
        TransactionsCompanion.insert(
          kind: txKindFromQuickEntryMode(_mode),
          amountMinor: _amountMinor,
          categoryId: Value(_categoryId!),
          accountId: _accountId!,
          loanId: _loanId != null ? Value(_loanId!) : const Value.absent(),
          cardId: _cardId != null ? Value(_cardId!) : const Value.absent(),
          dateKey: AppDate.dateKey(d),
          occurredAt: d.millisecondsSinceEpoch,
          note: Value(note),
          currency: 'INR',
          source: Value(source),
          createdAt: now.millisecondsSinceEpoch,
          updatedAt: now.millisecondsSinceEpoch,
        ),
      );

      // If editing, soft delete the old transaction
      if (widget.editing != null) {
        await repo.softDelete(widget.editing!.tx.id);
      }

      // Update last used account - handled by the FutureProvider query which returns
      // the most recent account from the database
      // No need to manually update as it's derived from the latest transaction

      // Show success animation
      setState(() {
        _showSuccess = true;
      });
      _successController.forward();

      // Auto-dismiss after success animation
      _successTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) {
          // Capture strings before the pop invalidates this context.
          final s = AppStrings.of(context);
          final savedMsg = s.saved(Money.inr(_amountMinor));
          final entryRemovedMsg = s.entryRemoved();
          final undoLabel = s.undo;
          nav.pop();
          widget.onSaved?.call();
          showSnack(
            messenger,
            _snack(
              savedMsg,
              undoLabel: undoLabel,
              onUndo: () async {
                await repo.softDelete(id);
                if (mounted) {
                  showSnack(messenger, snack(entryRemovedMsg));
                }
              },
            ),
          );
        }
      });
    } on Exception {
      if (mounted) {
        // Capture strings before the retry snackbar
        final s = AppStrings.of(context);
        final retryMsg = s.retry;
        showSnack(
          messenger,
          snack(retryMsg, action: SnackBarAction(label: s.retry, onPressed: () async {
            if (!mounted) return;
            setState(() => _saving = false);
            await _save();
          })),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  (String?, int?) _learnTarget(String? note) {
    if (note == null || note.isEmpty) return (null, null);

    // Get the smart suggestion for this note
    final inputs = [
      for (final c in _categoriesFor(_catKind))
        CategoryInput(c.id, c.name, c.kind, c.keywords),
    ];

    // Get recent note pairs and learned corrections from providers
    final recentNotes =
        ref.read(recentNotePairsProvider).value ?? const <(String, int)>[];
    final learned = ref.read(merchantLearningProvider).read();

    final suggestedCategoryId = SmartSuggest.guessCategory(
      note: note,
      kind: _catKind,
      categories: inputs,
      recentNotes: recentNotes,
      learned: learned,
    );

    // Only learn if user's selected category differs from the suggestion (correction)
    if (suggestedCategoryId != null && suggestedCategoryId == _categoryId) {
      return (null, null); // User accepted the suggestion, no correction
    }

    final key = MerchantLearningModel.keyFor(note, inputs);
    if (key.isEmpty) return (null, null);
    return (key, _categoryId);
  }

  CategoryKind get _catKind =>
      _kind == TxKind.income ? CategoryKind.income : CategoryKind.expense;

  List<Category> _categoriesFor(CategoryKind kind) {
    final all = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final usage =
        ref.watch(categoryUsageProvider).value ?? const <int, CategoryUsage>{};
    return orderCategories(all, usage, kind);
  }

  SnackBar _snack(
    String message, {
    required String undoLabel,
    required Future<void> Function() onUndo,
  }) {
    return snack(
      message,
      action: SnackBarAction(label: undoLabel, onPressed: () => onUndo()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accounts = (ref.watch(accountsProvider).value ?? const <Account>[])
        .where((a) => !a.isArchived)
        .toList();
    final categories = _categoriesFor(_catKind);
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    if (_showSuccess) {
      return _buildSuccessScreen(context);
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(context),
            _buildStepIndicator(context),
            Flexible(
              child: AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : AppMotion.standard,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: _buildStepContent(context, accounts, categories),
              ),
            ),
            _buildPinnedSaveBar(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final s = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Account loading skeleton
              if (_accountLoading)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: ShimmerSkeleton(width: 12, height: 12, radius: 6),
                ),
              Expanded(
                child: Text(
                  s.quickAdd,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              // Mic button
              IconButton(
                tooltip: s.voiceTitle,
                onPressed: () => showVoiceEntrySheet(context),
                icon: const Icon(Icons.mic_rounded),
              ),
              // Scan button
              IconButton(
                tooltip: s.scanSms,
                onPressed: () => showTransactionTextImport(context),
                icon: const Icon(Icons.receipt_long_rounded),
              ),
              // Loan scan button (visible in loan/card mode)
              if (isLoanOrCardMode)
                IconButton(
                  tooltip: s.quickScan,
                  onPressed: _showLoanScanSheet,
                  icon: const Icon(Icons.camera_alt_rounded),
                  // Disable when wizard data is being populated to avoid race
                  enabled: _loanWizardData == null || _loanWizardData.loanType == LoanType.personal,
                ),
              IconButton(
                tooltip: s.close,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Keep the kind selector on its own scrollable line so the header
          // never overflows on 360 dp screens or at 200% text scale.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(right: 12),
            child: SegmentedButton<TxKind>(
              selected: {_kind},
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity(horizontal: -4, vertical: -2),
              ),
              segments: [
                ButtonSegment(value: TxKind.expense, label: Text(s.spend)),
                ButtonSegment(value: TxKind.income, label: Text(s.income)),
                ButtonSegment(
                  value: TxKind.transfer,
                  label: Text(s.quickMove),
                ),
              ],
              onSelectionChanged: (s) {
                HapticFeedback.selectionClick();
                setState(() {
                  _kind = s.first;
                  _categoryId = null;
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepIndicator(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        children: List.generate(_totalSteps, (index) {
          final isActive = index == _currentStep;
          final isCompleted = index < _currentStep;
          return Expanded(
            child: Row(
              children: [
                Expanded(
                  child: AnimatedContainer(
                    duration: reduceMotion ? Duration.zero : AppMotion.fast,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isCompleted || isActive
                          ? scheme.primary
                          : scheme.outlineVariant.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                if (index < _totalSteps - 1) const SizedBox(width: 8),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStepContent(
    BuildContext context,
    List<Account> accounts,
    List<Category> categories,
  ) {
    // Add a loan/card selection step after category when mode is loan or card
    final isLoanOrCardMode = _mode == QuickEntryMode.loan || _mode == QuickEntryMode.card;

    switch (_currentStep) {
      case 0:
        return _AmountStep(
          key: const ValueKey('amount'),
          amountMinor: _amountMinor,
          kind: _kind,
          controller: _amountController,
          onAmountChanged: _onAmountChanged,
          onChipAmount: _applyChipAmount,
          onKindChanged: (k) => setState(() {
            _kind = txKindFromQuickEntryMode(_mode);
            _categoryId = null;
          }),
          onNext: _amountMinor > 0 ? _nextStep : null,
        );
      case 1:
        if (isLoanOrCardMode) {
          // After amount, go to loan/card wizard step
          return _LoanCardStep(
            key: const ValueKey('loan-card'),
            mode: _mode,
            selectedLoanId: _loanId,
            selectedCardId: _cardId,
            loanWizardData: _loanWizardData,
            cardWizardData: _cardWizardData,
            onLoanComplete: _onLoanWizardComplete,
            onCardComplete: _onCardWizardComplete,
          );
        }
        return _CategoryStep(
          key: const ValueKey('category'),
          categories: categories,
          selectedId: _categoryId,
          onTap: (id) {
            HapticFeedback.selectionClick();
            setState(() => _categoryId = id);
            _nextStep();
          },
        );
      case 2:
        if (isLoanOrCardMode && _loanId != null) {
          // After loan selection, go to account step
          return _AccountStep(
            key: const ValueKey('account'),
            accounts: accounts,
            selectedId: _accountId,
            onTap: (id) {
              HapticFeedback.selectionClick();
              setState(() => _accountId = id);
              _nextStep();
            },
          );
        }
        if (isLoanOrCardMode && _cardId != null) {
          // After card selection, go to account step
          return _AccountStep(
            key: const ValueKey('account'),
            accounts: accounts,
            selectedId: _accountId,
            onTap: (id) {
              HapticFeedback.selectionClick();
              setState(() => _accountId = id);
              _nextStep();
            },
          );
        }
        return _CategoryStep(
          key: const ValueKey('category'),
          categories: categories,
          selectedId: _categoryId,
          onTap: (id) {
            HapticFeedback.selectionClick();
            setState(() => _categoryId = id);
            _nextStep();
          },
        );
      case 3:
        if (isLoanOrCardMode && (_loanId != null || _cardId != null)) {
          // Loan/card already selected, go to note step
          return _NoteStep(
            key: const ValueKey('note'),
            controller: _noteController,
            templates: _templates,
            onNext: _nextStep,
          );
        }
        return _CategoryStep(
          key: const ValueKey('category'),
          categories: categories,
          selectedId: _categoryId,
          onTap: (id) {
            HapticFeedback.selectionClick();
            setState(() => _categoryId = id);
            _nextStep();
          },
        );
      case 4:
        if (isLoanOrCardMode && (_loanId != null || _cardId != null)) {
          // Loan/card already selected, go to review step
          return _ReviewStep(
            key: const ValueKey('review'),
            amountMinor: _amountMinor,
            kind: txKindFromQuickEntryMode(_mode),
            categoryId: _categoryId,
            accountId: _accountId,
            date: _date,
            note: _noteController.text.trim().isEmpty
                ? null
                : _noteController.text.trim(),
            onBack: _previousStep,
            onSave: _save,
          );
        }
        if (isLoanOrCardMode) {
          // Loan/card not yet selected, go to loan/card selection
          return _LoanCardStep(
            key: const ValueKey('loan-card'),
            mode: _mode,
            selectedLoanId: _loanId,
            selectedCardId: _cardId,
            loanWizardData: _loanWizardData,
            cardWizardData: _cardWizardData,
            onLoanComplete: _onLoanWizardComplete,
            onCardComplete: _onCardWizardComplete,
          );
        }
        return _ReviewStep(
          key: const ValueKey('review'),
          amountMinor: _amountMinor,
          kind: txKindFromQuickEntryMode(_mode),
          categoryId: _categoryId,
          accountId: _accountId,
          date: _date,
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
          onBack: _previousStep,
          onSave: _save,
        );
      case 5: // Extra step for loan/card selection when needed
        if (isLoanOrCardMode && _loanId == null && _cardId == null) {
          return _LoanCardStep(
            key: const ValueKey('loan-card'),
            mode: _mode,
            selectedLoanId: _loanId,
            selectedCardId: _cardId,
            loanWizardData: _loanWizardData,
            cardWizardData: _cardWizardData,
            onLoanComplete: _onLoanWizardComplete,
            onCardComplete: _onCardWizardComplete,
          );
        }
        return const SizedBox.shrink();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildPinnedSaveBar(BuildContext context) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final canSave =
        _amountMinor > 0 && _categoryId != null && _accountId != null;
    final isLastStep = _currentStep == _totalSteps - 1;

    // Determine if we can continue to next step
    bool canContinue = false;
    switch (_currentStep) {
      case 0: // Amount
        canContinue = _amountMinor > 0;
        break;
      case 1: // Category
        canContinue = _categoryId != null;
        break;
      case 2: // Account
        canContinue = _accountId != null;
        break;
      case 3: // Note (optional)
        canContinue = true; // Always can continue from note step
        break;
      case 4: // Review
        canContinue = canSave;
        break;
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.paddingOf(context).bottom + 12,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          if (_currentStep > 0)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _previousStep,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: Text(s.onbBack),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          if (_currentStep > 0) const SizedBox(width: 12),
          Expanded(
            flex: _currentStep > 0 ? 2 : 3,
            child: FilledButton(
              key: const ValueKey('save-button'),
              onPressed: isLastStep
                  ? (canSave ? _save : null)
                  : (canContinue ? _nextStep : null),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(_actionLabel(canContinue, s)),
            ),
          ),
        ],
      ),
    );
  }

  String _actionLabel(bool canContinue, AppStrings s) {
    if (_currentStep == _totalSteps - 1) {
      // Review step - Save
      if (_amountMinor <= 0) return s.save;
      final amt = Money.inr(_amountMinor);
      return switch (_kind) {
        TxKind.income => s.format('saveIncome', {'amount': amt}),
        TxKind.transfer => s.format('saveTransfer', {'amount': amt}),
        _ => s.format('saveExpense', {'amount': amt}),
      };
    } else {
      // Intermediate steps - Continue
      return s.onbContinue;
    }
  }

  Widget _buildSuccessScreen(BuildContext context) {
    final s = AppStrings.of(context);
    final palette = AppPalette.of(context);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 40),
          ScaleTransition(
            scale: _successScale,
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: palette.success.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_rounded,
                size: 50,
                color: palette.success,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            s.quickSaved,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: palette.success,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            Money.inr(_amountMinor),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: AppType.moneyFeatures,
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // --- Scan document for loan creation ---
  Future<void> _showLoanScanSheet() async {
    await DocumentScanSheet.show(
      context,
      target: DocTarget.loan,
      onConfirmed: (outcome) async {
        final d = outcome.loan;
        if (d == null || !mounted) return;
        setState(() {
          // Map OCR-extracted fields to wizard state
          if (d.type != null) {
            // Find the matching LoanType chip
            for (final type in LoanType.values) {
              if (type.label == d.type) {
                _loanType.value = type;
                break;
              }
            }
          }
          if (d.rateKind != null) {
            _rateKind.value = d.rateKind!;
          }
          if (d.annualRatePct != null) {
            _ratePct.value = d.annualRatePct!;
          }
          if (d.tenureMonths != null) {
            _tenureMonths.value = d.tenureMonths!;
          }
          if (d.startDate != null) {
            _firstEmiDate.value = d.startDate!;
          }
          if (d.dueDay != null) {
            _dueDay.value = d.dueDay!;
          }
          if (d.processingFeeMinor != null) {
            _processingFee.value = d.processingFeeMinor!;
          }
          if (d.gstMinor != null) {
            _otherCharges.value = d.gstMinor!;
          }
          if (d.foreclosurePct != null) {
            // Could store as additional data if needed
          }
          _error = null;
        });
        if (mounted) {
          showSnack(
            ScaffoldMessenger.of(context),
            snack('Details filled from the document — check and complete wizard'),
          );
        }
      },
    );
  }

  // Accessibility: respect reduce-motion
  bool get reduceMotion => MediaQuery.of(context).disableAnimations;
}

// ============================================================================
// Step Widgets
// ============================================================================

class _AmountStep extends StatelessWidget {
  final int amountMinor;
  final TxKind kind;
  final TextEditingController controller;
  final ValueChanged<String> onAmountChanged;
  final void Function(int rupees, {required bool add}) onChipAmount;
  final ValueChanged<TxKind> onKindChanged;
  final VoidCallback? onNext;

  const _AmountStep({
    super.key,
    required this.amountMinor,
    required this.kind,
    required this.controller,
    required this.onAmountChanged,
    required this.onChipAmount,
    required this.onKindChanged,
    this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Semantic label for TalkBack
          Semantics(
            label: s.quickEnterAmount,
            textField: true,
            child: TextField(
              key: const Key('quick-amount-field'),
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              style: TextStyle(
                fontSize: 56,
                fontWeight: FontWeight.w800,
                letterSpacing: -2,
                color: scheme.onSurface,
              ),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                hintText: '0.00',
                hintStyle: TextStyle(
                  fontSize: 56,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -2,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
                border: InputBorder.none,
                prefixText: '₹ ',
                prefixStyle: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 24),
              ),
              onChanged: onAmountChanged,
            ),
          ),
          const SizedBox(height: 8),
          // Quick amount chips: tap sets, long-press adds.
          _QuickAmountChips(onChipAmount: onChipAmount),
          const SizedBox(height: 4),
          Center(
            child: Text(
              s.quickTapToSet,
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 20),
          // Kind selector (already in header, but show here for clarity in step 0)
          SegmentedButton<TxKind>(
            selected: {kind},
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: TxKind.expense, label: Text(s.spend)),
              ButtonSegment(value: TxKind.income, label: Text(s.income)),
              ButtonSegment(value: TxKind.transfer, label: Text(s.quickMove)),
            ],
            onSelectionChanged: (s) => onKindChanged(s.first),
          ),
          const SizedBox(height: 16),
          // Continue button hint
          if (onNext != null)
            Center(
              child: Text(
                s.quickContinueOrEnter,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuickAmountChips extends StatelessWidget {
  final void Function(int rupees, {required bool add}) onChipAmount;

  const _QuickAmountChips({required this.onChipAmount});

  static const _presets = [10, 20, 50, 100, 200, 500];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // A single horizontally scrollable row keeps every chip on one line, so
    // the last preset is never orphaned on its own row on narrow screens.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          for (final amt in _presets)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: scheme.surfaceContainerHigh,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onChipAmount(amt, add: false),
                  onLongPress: () => onChipAmount(amt, add: true),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    child: Text(
                      '₹$amt',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CategoryStep extends StatelessWidget {
  final List<Category> categories;
  final int? selectedId;
  final ValueChanged<int> onTap;

  const _CategoryStep({
    super.key,
    required this.categories,
    this.selectedId,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    if (categories.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            s.quickNoCategories,
            style: TextStyle(color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.quickCategoryLabel,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: categories.map((c) {
              final selected = c.id == selectedId;
              return _SelectableChip(
                emoji: c.emoji,
                label: c.name,
                selected: selected,
                onTap: () => onTap(c.id),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _AccountStep extends StatelessWidget {
  final List<Account> accounts;
  final int? selectedId;
  final ValueChanged<int> onTap;

  const _AccountStep({
    super.key,
    required this.accounts,
    this.selectedId,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    if (accounts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            s.quickNoAccounts,
            style: TextStyle(color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.account,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: accounts.map((a) {
              final selected = a.id == selectedId;
              return _SelectableChip(
                emoji: a.emoji,
                label: a.name,
                selected: selected,
                onTap: () => onTap(a.id),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _NoteStep extends StatelessWidget {
  final TextEditingController controller;
  final List<QuickRepeat> templates;
  final VoidCallback onNext;

  const _NoteStep({
    super.key,
    required this.controller,
    required this.templates,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.upiMandatesNoteLabel,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Semantics(
            label: s.quickNoteFieldSemantic,
            textField: true,
            child: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: s.noteHint,
                prefixIcon: const Icon(Icons.notes_rounded, size: 20),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: scheme.surfaceContainerHigh,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
              onSubmitted: (_) => onNext(),
            ),
          ),
          if (templates.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              s.quickTemplates,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: templates.take(5).map((t) {
                final src = t.source;
                final emoji = src.category?.emoji ?? src.account?.emoji ?? '↺';
                return ActionChip(
                  avatar: EmojiIcon(emoji, size: 16),
                  label: Text(
                    '${Money.inr(src.tx.amountMinor)} • ${src.category?.name ?? src.account?.name ?? ''}',
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    controller.text = src.tx.note ?? '';
                    onNext();
                  },
                  backgroundColor: scheme.secondaryContainer.withValues(
                    alpha: 0.5,
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReviewStep extends ConsumerWidget {
  final int amountMinor;
  final TxKind kind;
  final int? categoryId;
  final int? accountId;
  final DateTime date;
  final String? note;
  final VoidCallback onBack;
  final VoidCallback onSave;

  const _ReviewStep({
    super.key,
    required this.amountMinor,
    required this.kind,
    required this.categoryId,
    required this.accountId,
    required this.date,
    this.note,
    required this.onBack,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    // Get category/account names
    final allCategories =
        ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final allAccounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final category = allCategories.firstWhere(
      (c) => c.id == categoryId,
      orElse: () => Category(
        id: -1,
        name: '',
        kind: CategoryKind.expense,
        emoji: '',
        colorValue: 0,
        parentId: null,
        sortOrder: 0,
        isDefault: false,
        isArchived: false,
        keywords: '',
      ),
    );
    final account = allAccounts.firstWhere(
      (a) => a.id == accountId,
      orElse: () => Account(
        id: -1,
        name: '',
        type: AccountType.cash,
        openingBalanceMinor: 0,
        emoji: '',
        colorValue: 0,
        sortOrder: 0,
        isArchived: false,
        isDemo: false,
        createdAt: 0,
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.goalReview,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 20),
          // Amount
          _ReviewRow(
            label: kind == TxKind.income
                ? s.income
                : kind == TxKind.transfer
                ? s.move
                : s.quickExpense,
            value: Money.inr(amountMinor),
            valueStyle: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              fontFeatures: AppType.moneyFeatures,
              color: kind == TxKind.income
                  ? AppPalette.of(context).success
                  : kind == TxKind.transfer
                  ? scheme.primary
                  : scheme.onSurface,
            ),
          ),
          const Divider(height: 24),
          // Category
          if (category.id != -1)
            _ReviewRow(
              label: s.quickCategoryLabel,
              value: '${category.emoji}  ${category.name}',
              leading: true,
            ),
          // Account
          if (account.id != -1)
            _ReviewRow(
              label: s.account,
              value: '${account.emoji}  ${account.name}',
              leading: true,
            ),
          // Date
          _ReviewRow(label: s.quickDateLabel, value: AppDate.fmtDate(date)),
          // Note
          if (note != null && note!.isNotEmpty)
            _ReviewRow(label: s.quickNoteLabel, value: note!),
          const SizedBox(height: 24),
          // Save button handled by pinned bar
          Center(
            child: Text(
              s.quickReviewAndTapSave,
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  final String label;
  final String value;
  final TextStyle? valueStyle;
  final bool leading;

  const _ReviewRow({
    required this.label,
    required this.value,
    this.valueStyle,
    this.leading = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading) const SizedBox(width: 4),
          Expanded(
            flex: leading ? 0 : 2,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (leading) const SizedBox(width: 12),
          Expanded(
            flex: leading ? 3 : 2,
            child: Text(
              value,
              style:
                  valueStyle ??
                  TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
              textAlign: leading ? TextAlign.left : TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectableChip extends StatefulWidget {
  final String emoji;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SelectableChip({
    required this.emoji,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_SelectableChip> createState() => _SelectableChipState();
}

class _SelectableChipState extends State<_SelectableChip> {
  double _scale = 1.0;

  void _setScale(double value) {
    if (!mounted || _scale == value) return;
    setState(() => _scale = value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => _setScale(0.96),
      onTapUp: (_) => _setScale(1.0),
      onTapCancel: () => _setScale(1.0),
      child: AnimatedScale(
        scale: _scale,
        duration: reduceMotion ? Duration.zero : AppMotion.fast,
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: reduceMotion ? Duration.zero : AppMotion.fast,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: widget.selected
                ? scheme.primaryContainer
                : scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: widget.selected
                  ? scheme.primary.withValues(alpha: 0.7)
                  : scheme.outlineVariant.withValues(alpha: 0.5),
              width: widget.selected ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              EmojiIcon(widget.emoji, size: 18),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: widget.selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Step for selecting loan or card when mode is loan or card.
/// Collects all needed fields: loan type, rate, tenure, dates, pay-from account (loan)
/// or nickname, bank, limit, due date (card), then advances to account step.
class _LoanCardStep extends ConsumerWidget {
  final QuickEntryMode mode;
  final int? selectedLoanId;
  final int? selectedCardId;
  final LoanWizardData? loanWizardData;
  final CardWizardData? cardWizardData;
  final void Function(LoanWizardData)? onLoanComplete;
  final void Function(CardWizardData)? onCardComplete;

  const _LoanCardStep({
    super.key,
    required this.mode,
    required this.selectedLoanId,
    required this.selectedCardId,
    this.loanWizardData,
    this.cardWizardData,
    this.onLoanComplete,
    this.onCardComplete,
  });

  // --- Loan wizard state ---
  final _loanType = Value<LoanType>(LoanType.personal);
  final _rateKind = Value<RateKind>(RateKind.reducing);
  final _ratePct = Value<double>(12.0);
  final _tenureMonths = Value<int>(12);
  final _firstEmiDate = Value<DateTime>(DateTime.now());
  final _payFromAccountId = Value<int?>(null);
  final _processingFee = Value<double>(0.0);
  final _insuranceFee = Value<double>(0.0);
  final _otherCharges = Value<double>(0.0);

  // --- Card wizard state ---
  final _cardNickname = ValueString('');
  final _cardBank = ValueString('');
  final _cardLast4 = ValueString('0000');
  final _cardLimit = Value<int>(50000);
  final _statementDay = Value<int>(1);
  final _dueDay = Value<int>(1);
  final _cardInterestRate = Value<double>(12.0);
  final _annualFee = Value<double>(0.0);
  final _gstPct = Value<double>(18.0);
  final _annualFeeWaiver = Value<bool>(false);

  // --- Helpers ---
  LoanWizardData _buildLoanWizard() {
    final date = _firstEmiDate.value;
    return LoanWizardData(
      loanType: _loanType.value,
      rateKind: _rateKind.value,
      ratePct: _ratePct.value,
      tenureMonths: _tenureMonths.value,
      firstEmiDate: date,
      payFromAccountId: _payFromAccountId.value,
      processingFee: _processingFee.value,
      insuranceFee: _insuranceFee.value,
      otherCharges: _otherCharges.value,
    );
  }

  CardWizardData _buildCardWizard() {
    return CardWizardData(
      nickname: _cardNickname.value,
      bank: _cardBank.value,
      last4: _cardLast4.value,
      limit: _cardLimit.value,
      statementDay: _statementDay.value,
      dueDay: _dueDay.value,
      interestRate: _cardInterestRate.value,
      annualFee: _annualFee.value,
      gstPct: _gstPct.value,
      annualFeeWaiver: _annualFeeWaiver.value,
    );
  }

  // --- Loan Type Selector ---
  Widget _buildLoanTypeSelector(BuildContext context) {
    final s = AppStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.quickLoanType,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: LoanType.values.map((type) {
            final isSelected = _loanType.value == type;
            return ChoiceChip(
              label: Text(type.label),
              selected: isSelected,
              onSelected: (selected) {
                HapticFeedback.selectionClick();
                setState(() => _loanType.value = selected ? type : _loanType.value);
              },
              avatar: EmojiIcon(type.emoji, size: 18),
              labelPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            );
          }).toList(),
        ),
      ],
    );
  }

  // --- Rate Kind Selector ---
  Widget _buildRateKindSelector(BuildContext context) {
    final s = AppStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.quickRateType,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _RateChip(RateKind.reducing,
                  isSelected: _rateKind.value == RateKind.reducing),
              onTap: () => setState(() => _rateKind.value = RateKind.reducing),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _RateChip(RateKind.flat,
                  isSelected: _rateKind.value == RateKind.flat),
              onTap: () => setState(() => _rateKind.value = RateKind.flat),
            ),
          ],
        ),
      ],
    );
  }

  // --- Card Bank Selector ---
  Widget _buildCardBankSelector(BuildContext context) {
    final s = AppStrings.of(context);
    final banks = <String>['HDFC', 'ICICI', 'SBI', 'Axis', 'IndusInd', 'Other'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.quickCardBank,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: banks.map((bank) {
            final isSelected = _cardBank.value == bank;
            return ChoiceChip(
              label: Text(bank),
              selected: isSelected,
              onSelected: (selected) {
                HapticFeedback.selectionClick();
                setState(() => _cardBank.value = selected ? bank : _cardBank.value);
              },
            );
          }).toList(),
        ),
      ],
    );
  }

  // --- Save Loan button ---
  Widget _buildLoanSaveButton(BuildContext context) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    return FilledButton(
      onPressed: () {
        HapticFeedback.mediumImpact();
        final data = _buildLoanWizard();
        if (onLoanComplete != null) {
          onLoanComplete!(data);
        } else {
          // Fallback: create loan and select it
          // (This path is handled by _onLoanWizardComplete in the state)
        }
      },
      child: Text(s.onbDone),
    );
  }

  // --- Save Card button ---
  Widget _buildCardSaveButton(BuildContext context) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    return FilledButton(
      onPressed: () {
        HapticFeedback.mediumImpact();
        final data = _buildCardWizard();
        if (onCardComplete != null) {
          onCardComplete!(data);
        }
      },
      child: Text(s.onbDone),
    );
  }
}

class _RateChip extends StatelessWidget {
  final RateKind kind;
  final bool isSelected;
  final VoidCallback onTap;
  final String label;
  final String subtitle;

  const _RateChip(this.kind, {required this.isSelected, required this.onTap,
    this.label = '', this.subtitle = ''});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.tune, size: 16, color: Colors.grey),
            const SizedBox(width: 6),
            Text(
              kind == RateKind.reducing ? 'Reducing' : 'Flat',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isSelected ? scheme.onPrimaryContainer : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Wizard data container for loan fields
class LoanWizardData {
  final LoanType loanType;
  final RateKind rateKind;
  final double ratePct; // e.g., 12.0 for 12%
  final int tenureMonths; // e.g., 12, 24, 36, 60
  final DateTime firstEmiDate;
  final int? payFromAccountId; // null if not selected yet
  final double processingFee; // in paise (0 if none)
  final double insuranceFee; // in paise (0 if none)
  final double otherCharges; // in paise (0 if none)

  const LoanWizardData({
    required this.loanType,
    required this.rateKind,
    required this.ratePct,
    required this.tenureMonths,
    required this.firstEmiDate,
    required this.payFromAccountId,
    required this.processingFee,
    required this.insuranceFee,
    required this.otherCharges,
  });
}

/// Wizard data container for card fields
class CardWizardData {
  final String nickname;
  final String bank;
  final String last4; // last 4 digits only
  final int limit; // in paise
  final int statementDay; // 1-31
  final int dueDay; // 1-31
  final double interestRate; // percentage e.g., 12.0
  final double annualFee; // in paise (0 if none)
  final double gstPct; // e.g., 18.0
  final bool annualFeeWaiver; // true if GST waiver applies

  const CardWizardData({
    required this.nickname,
    required this.bank,
    required this.last4,
    required this.limit,
    required this.statementDay,
    required this.dueDay,
    required this.interestRate,
    required this.annualFee,
    required this.gstPct,
    required this.annualFeeWaiver,
  });
}

/// Convenience extension for string-valued state
class ValueString {
  final String value;
  ValueString(this.value);
}
