import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/category_presets.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';
import '../settings/language_controller.dart';
import '../settings/theme_controller.dart';
import 'bootstrap_provider.dart';

/// Guided first-run setup (roadmap B4): language & who -> money rhythm ->
/// first budget & optional sample data -> look & feel.
///
/// Every visible string comes from [AppStrings] so the language picked on the
/// first step applies to the rest of the wizard immediately. Finishing writes
/// only local state: profile row, default accounts/categories, an optional
/// overall budget, optional demo rows (marked `isDemo`), and the onboarded
/// flag in SharedPreferences. Nothing leaves the device.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _stepCount = 4;
  static const _languages = <(String, String)>[
    ('en', 'English'),
    ('hi', 'हिन्दी'),
    ('or', 'ଓଡ଼ିଆ'),
  ];

  final _page = PageController();
  final _name = TextEditingController();
  final _income = TextEditingController();
  final _budget = TextEditingController();
  int _step = 0;
  int _incomeDay = 1;
  String _currency = 'INR';
  bool _useDemo = false;
  String? _budgetError;
  String? _incomeError;
  bool _busy = false;

  @override
  void dispose() {
    _page.dispose();
    _name.dispose();
    _income.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final t = AppStrings.of(context);
    if (_step == 0 && _name.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.onbNameRequired)));
      return;
    }
    if (_step == 1) {
      final raw = _income.text.trim();
      if (raw.isNotEmpty && Money.parse(raw) <= 0) {
        setState(() => _incomeError = t.onbIncomeInvalid);
        return;
      }
    }
    if (_step == 2) {
      final raw = _budget.text.trim();
      final minor = raw.isEmpty ? 0 : Money.parse(raw);
      if (raw.isNotEmpty && minor <= 0) {
        setState(() => _budgetError = t.onbBudgetInvalid);
        return;
      }
    }
    if (_step < _stepCount - 1) {
      setState(() {
        _step++;
        _incomeError = null;
        _budgetError = null;
      });
      final duration = AppMotion.maybe(context, AppMotion.standard);
      if (duration == Duration.zero) {
        _page.jumpToPage(_step);
      } else {
        await _page.nextPage(duration: duration, curve: Curves.easeOutCubic);
      }
    } else {
      await _finish();
    }
  }

  Future<void> _back() async {
    if (_busy) return;
    setState(() => _step--);
    final duration = AppMotion.maybe(context, AppMotion.standard);
    if (duration == Duration.zero) {
      _page.jumpToPage(_step);
    } else {
      await _page.previousPage(duration: duration, curve: Curves.easeOutCubic);
    }
  }

  Future<void> _finish() async {
    final t = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(t.onbNameRequired)));
      return;
    }
    final budgetRaw = _budget.text.trim();
    final budgetMinor = budgetRaw.isEmpty ? 0 : Money.parse(budgetRaw);
    if (budgetRaw.isNotEmpty && budgetMinor <= 0) {
      messenger.showSnackBar(SnackBar(content: Text(t.onbBudgetInvalid)));
      return;
    }
    final incomeRaw = _income.text.trim();
    final incomeMinor = incomeRaw.isEmpty ? 0 : Money.parse(incomeRaw);
    if (incomeRaw.isNotEmpty && incomeMinor <= 0) {
      messenger.showSnackBar(SnackBar(content: Text(t.onbIncomeInvalid)));
      return;
    }
    setState(() => _busy = true);
    try {
      final profiles = ref.read(profileRepoProvider);
      // Idempotent on retry: if a previous finish wrote the profile and then
      // failed later, update that row instead of inserting a second profile.
      final existing = await profiles.current();
      if (existing == null) {
        await profiles.create(
          name: name,
          monthlyIncomeMinor: incomeMinor,
          incomeDay: _incomeDay,
          currency: _currency,
        );
      } else {
        await profiles.update(
          id: existing.id,
          name: name,
          monthlyIncomeMinor: incomeMinor,
          incomeDay: _incomeDay,
          currency: _currency,
        );
      }
      await ref.read(seedServiceProvider).seedDefaults();
      // Write the real overall budget before loading demo data so the demo
      // loader sees it and does not seed a second (demo) overall budget.
      if (budgetMinor > 0) {
        await ref
            .read(budgetRepoProvider)
            .upsert(
              categoryId: null,
              amountMinor: budgetMinor,
              rollover: false,
            );
      }
      if (_useDemo) {
        await ref.read(demoServiceProvider).load();
      }
      await ref.read(settingsStoreProvider).setOnboarded(true);
      ref.invalidate(bootstrapProvider);
    } catch (e, st) {
      debugPrint('Onboarding finish failed: $e\n$st');
      messenger.showSnackBar(SnackBar(content: Text(t.onbFinishFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final language = ref.watch(languageControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Semantics(
                liveRegion: true,
                label: t.onbStepOf(_step + 1, _stepCount),
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      for (var i = 0; i < _stepCount; i++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: AppMotion.maybe(context, AppMotion.fast),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            height: 6,
                            decoration: BoxDecoration(
                              color: i <= _step
                                  ? scheme.primary
                                  : scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _page,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _WhoStep(
                    name: _name,
                    currency: _currency,
                    language: language,
                    languages: _languages,
                    onCurrency: (c) => setState(() => _currency = c),
                    onLanguage: (code) async {
                      HapticFeedback.selectionClick();
                      await ref
                          .read(languageControllerProvider.notifier)
                          .setLanguage(code);
                    },
                  ),
                  _RhythmStep(
                    income: _income,
                    incomeDay: _incomeDay,
                    incomeError: _incomeError,
                    onIncomeChanged: () {
                      if (_incomeError != null) {
                        setState(() => _incomeError = null);
                      }
                    },
                    onDay: (d) => setState(() => _incomeDay = d),
                  ),
                  _PlanStep(
                    budget: _budget,
                    budgetError: _budgetError,
                    useDemo: _useDemo,
                    onBudgetChanged: () {
                      if (_budgetError != null) {
                        setState(() => _budgetError = null);
                      }
                    },
                    onDemo: (v) {
                      HapticFeedback.selectionClick();
                      setState(() => _useDemo = v);
                    },
                  ),
                  _StyleStep(
                    onAccent: (i) async {
                      HapticFeedback.selectionClick();
                      await ref
                          .read(themeControllerProvider.notifier)
                          .setAccent(i);
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Row(
                children: [
                  if (_step > 0) ...[
                    IconButton.outlined(
                      tooltip: t.onbBack,
                      onPressed: _busy ? null : _back,
                      icon: const Icon(Icons.arrow_back),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _busy ? null : _next,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 52),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            )
                          : Text(
                              _step == _stepCount - 1
                                  ? t.onbStartTracking
                                  : t.onbContinue,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 16),
                            ),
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

class _WhoStep extends StatelessWidget {
  final TextEditingController name;
  final String currency;
  final String language;
  final List<(String, String)> languages;
  final ValueChanged<String> onCurrency;
  final ValueChanged<String> onLanguage;
  const _WhoStep({
    required this.name,
    required this.currency,
    required this.language,
    required this.languages,
    required this.onCurrency,
    required this.onLanguage,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      key: const PageStorageKey('onboarding_who'),
      // Own scroll controller: the four steps sit in one Scaffold, so the
      // default PrimaryScrollController would share one offset across pages.
      primary: false,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      children: [
        Row(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                '₹',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                t.onbNamaste,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          t.onbWelcome,
          style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 24),
        Text(t.onbLanguage, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (code, label) in languages)
              ChoiceChip(
                label: Text(label),
                selected: language == code,
                onSelected: (_) => onLanguage(code),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text(t.onbYourName, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: t.onbNameHint),
        ),
        const SizedBox(height: 20),
        Text(t.onbCurrency, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: currency,
          isExpanded: true,
          items: [
            for (final c in supportedCurrencies)
              DropdownMenuItem(
                value: c,
                child: Text(c == 'INR' ? t.onbCurrencyInr : c),
              ),
          ],
          onChanged: (v) => onCurrency(v ?? 'INR'),
        ),
      ],
    );
  }
}

class _RhythmStep extends StatelessWidget {
  final TextEditingController income;
  final int incomeDay;
  final String? incomeError;
  final VoidCallback onIncomeChanged;
  final ValueChanged<int> onDay;
  const _RhythmStep({
    required this.income,
    required this.incomeDay,
    required this.incomeError,
    required this.onIncomeChanged,
    required this.onDay,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    const chips = [1, 5, 10, 15, 25];
    return ListView(
      key: const PageStorageKey('onboarding_rhythm'),
      // Own scroll controller: the four steps sit in one Scaffold, so the
      // default PrimaryScrollController would share one offset across pages.
      primary: false,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      children: [
        Text(
          t.onbRhythmTitle,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          t.onbRhythmSubtitle,
          style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 28),
        Text(
          t.onbMonthlyIncomeOptional,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: income,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => onIncomeChanged(),
          decoration: InputDecoration(
            prefixText: '₹ ',
            hintText: t.onbIncomeHint,
            errorText: incomeError,
          ),
        ),
        const SizedBox(height: 24),
        Text(t.onbMonthStartsOn, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in chips)
              ChoiceChip(
                label: Text(d == 1 ? t.onbFirstDay : '$d'),
                selected: incomeDay == d,
                onSelected: (_) => onDay(d),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text(t.onbDay, style: TextStyle(color: scheme.onSurfaceVariant)),
            Expanded(
              child: Slider(
                value: incomeDay.toDouble(),
                min: 1,
                max: 31,
                divisions: 30,
                label: t.onbDayValue(incomeDay),
                onChanged: (v) => onDay(v.round()),
              ),
            ),
            SizedBox(
              width: 40,
              child: Text(
                '$incomeDay',
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PlanStep extends StatelessWidget {
  final TextEditingController budget;
  final String? budgetError;
  final bool useDemo;
  final VoidCallback onBudgetChanged;
  final ValueChanged<bool> onDemo;
  const _PlanStep({
    required this.budget,
    required this.budgetError,
    required this.useDemo,
    required this.onBudgetChanged,
    required this.onDemo,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      key: const PageStorageKey('onboarding_plan'),
      // Own scroll controller: the four steps sit in one Scaffold, so the
      // default PrimaryScrollController would share one offset across pages.
      primary: false,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      children: [
        Text(
          t.onbPlanTitle,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          t.onbPlanSubtitle,
          style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 28),
        Text(
          t.onbFirstBudgetLabel,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: budget,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => onBudgetChanged(),
          decoration: InputDecoration(
            prefixText: '₹ ',
            hintText: t.onbBudgetHint,
            errorText: budgetError,
          ),
        ),
        const SizedBox(height: 20),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Icon(
            Icons.science_outlined,
            color: useDemo ? scheme.primary : scheme.onSurfaceVariant,
          ),
          title: Text(t.onbDemoTitle),
          subtitle: Text(t.onbDemoSubtitle),
          value: useDemo,
          onChanged: onDemo,
        ),
      ],
    );
  }
}

class _StyleStep extends ConsumerWidget {
  final ValueChanged<int> onAccent;
  const _StyleStep({required this.onAccent});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = ref.watch(themeControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      key: const PageStorageKey('onboarding_style'),
      // Own scroll controller: the four steps sit in one Scaffold, so the
      // default PrimaryScrollController would share one offset across pages.
      primary: false,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      children: [
        Text(
          t.onbStyleTitle,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          t.onbStyleSubtitle,
          style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final (i, a) in accentOptions.indexed)
              Semantics(
                button: true,
                selected: theme.accentIndex == i,
                label: t.onbAccentLabel(i + 1),
                child: GestureDetector(
                  onTap: () => onAccent(i),
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: a.color,
                      shape: BoxShape.circle,
                    ),
                    child: theme.accentIndex == i
                        ? const Icon(Icons.check, color: Colors.white, size: 26)
                        : null,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 28),
        Text(t.onbTheme, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(t.onbThemeSystem),
                icon: const Icon(Icons.brightness_auto),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(t.onbThemeLight),
                icon: const Icon(Icons.light_mode),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text(t.onbThemeDark),
                icon: const Icon(Icons.dark_mode),
              ),
            ],
            selected: {theme.mode},
            onSelectionChanged: (s) =>
                ref.read(themeControllerProvider.notifier).setMode(s.first),
          ),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.onbAmoledTitle),
          subtitle: Text(t.onbAmoledSubtitle),
          value: theme.amoled,
          onChanged: (v) =>
              ref.read(themeControllerProvider.notifier).setAmoled(v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.onbPrivacyTitle),
          subtitle: Text(t.onbPrivacySubtitle),
          value: theme.privacyMode,
          onChanged: (v) =>
              ref.read(themeControllerProvider.notifier).setPrivacy(v),
        ),
      ],
    );
  }
}
