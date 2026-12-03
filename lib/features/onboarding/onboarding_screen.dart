import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/category_presets.dart';
import '../../core/formatting/money.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';
import '../settings/theme_controller.dart';
import 'bootstrap_provider.dart';

/// Three quick steps: who → money rhythm → look & feel.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _page = PageController();
  final _name = TextEditingController(text: 'Arabinda');
  final _income = TextEditingController();
  int _step = 0;
  int _incomeDay = 1;
  String _currency = 'INR';
  bool _busy = false;

  @override
  void dispose() {
    _page.dispose();
    _name.dispose();
    _income.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    if (_step < 2) {
      setState(() => _step++);
      await _page.nextPage(
        duration: AppMotion.maybe(context, AppMotion.standard),
        curve: Curves.easeOutCubic,
      );
    } else {
      await _finish();
    }
  }

  Future<void> _back() async {
    setState(() => _step--);
    await _page.previousPage(
      duration: AppMotion.maybe(context, AppMotion.standard),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _finish() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please tell us your name')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final incomeMinor =
          _income.text.trim().isEmpty ? 0 : Money.parse(_income.text);
      await ref.read(profileRepoProvider).create(
            name: name,
            monthlyIncomeMinor: incomeMinor,
            incomeDay: _incomeDay,
            currency: _currency,
          );
      await ref.read(seedServiceProvider).seedDefaults();
      await ref.read(settingsStoreProvider).setOnboarded(true);
      ref.invalidate(bootstrapProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _page,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _WhoStep(
                    name: _name,
                    currency: _currency,
                    onCurrency: (c) => setState(() => _currency = c),
                  ),
                  _RhythmStep(
                    income: _income,
                    incomeDay: _incomeDay,
                    onDay: (d) => setState(() => _incomeDay = d),
                  ),
                  _StyleStep(onAccent: (i) async {
                    HapticFeedback.selectionClick();
                    await ref.read(themeControllerProvider.notifier).setAccent(i);
                  }),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(3, (i) {
                      final active = i == _step;
                      return AnimatedContainer(
                        duration: AppMotion.maybe(context, AppMotion.fast),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 26 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active ? scheme.primary : scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (_step > 0) ...[
                        IconButton.outlined(
                          onPressed: _back,
                          icon: const Icon(Icons.arrow_back),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: FilledButton(
                          onPressed: _busy ? null : _next,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 52),
                          ),
                          child: _busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(strokeWidth: 2.5),
                                )
                              : Text(
                                  _step == 2 ? 'Start tracking' : 'Continue',
                                  style: const TextStyle(fontSize: 16),
                                ),
                        ),
                      ),
                    ],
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
  final ValueChanged<String> onCurrency;
  const _WhoStep({required this.name, required this.currency, required this.onCurrency});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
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
            Text(
              'Namaste 👋',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Welcome to your private money diary. Everything stays on this device.',
          style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 28),
        Text('Your name',
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Arabinda'),
        ),
        const SizedBox(height: 20),
        Text('Currency', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: currency,
          items: [
            for (final c in supportedCurrencies)
              DropdownMenuItem(
                value: c,
                child: Text(c == 'INR' ? '₹  INR (Rupee)' : c),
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
  final ValueChanged<int> onDay;
  const _RhythmStep({required this.income, required this.incomeDay, required this.onDay});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const chips = [1, 5, 10, 15, 25];
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      children: [
        Text(
          'Your money rhythm 📅',
          style: Theme.of(context)
              .textTheme
              .headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          'We count your month from salary day to salary day, not the 1st.',
          style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 28),
        Text('Monthly income (optional)',
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        TextField(
          controller: income,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            prefixText: '₹ ',
            hintText: 'e.g. 45,000',
          ),
        ),
        const SizedBox(height: 24),
        Text('Month starts on', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final d in chips) ...[
                ChoiceChip(
                  label: Text(d == 1 ? '1st' : '$d'),
                  selected: incomeDay == d,
                  onSelected: (_) => onDay(d),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text('Day', style: TextStyle(color: scheme.onSurfaceVariant)),
            Expanded(
              child: Slider(
                value: incomeDay.toDouble(),
                min: 1,
                max: 31,
                divisions: 30,
                label: '$incomeDay${_ordinal(incomeDay)}',
                onChanged: (v) => onDay(v.round()),
              ),
            ),
            SizedBox(
              width: 64,
              child: Text(
                '$incomeDay${_ordinal(incomeDay)}',
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static String _ordinal(int d) {
    if (d >= 11 && d <= 13) return 'th';
    return switch (d % 10) {
      1 => 'st',
      2 => 'nd',
      3 => 'rd',
      _ => 'th',
    };
  }
}

class _StyleStep extends ConsumerWidget {
  final ValueChanged<int> onAccent;
  const _StyleStep({required this.onAccent});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(themeControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      children: [
        Text(
          'Make it yours 🎨',
          style: Theme.of(context)
              .textTheme
              .headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          'Pick an accent — it applies instantly. You can change everything later in Settings.',
          style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final (i, a) in accentOptions.indexed)
              GestureDetector(
                onTap: () => onAccent(i),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: a.color,
                    shape: BoxShape.circle,
                  ),
                  child: t.accentIndex == i
                      ? const Icon(Icons.check, color: Colors.white, size: 26)
                      : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 28),
        Text('Theme', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto)),
            ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode)),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode)),
          ],
          selected: {t.mode},
          onSelectionChanged: (s) =>
              ref.read(themeControllerProvider.notifier).setMode(s.first),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('AMOLED black'),
          subtitle: const Text('True black in dark mode — saves battery'),
          value: t.amoled,
          onChanged: (v) => ref.read(themeControllerProvider.notifier).setAmoled(v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Privacy mode'),
          subtitle: const Text('Hide amounts until you tap to reveal'),
          value: t.privacyMode,
          onChanged: (v) => ref.read(themeControllerProvider.notifier).setPrivacy(v),
        ),
      ],
    );
  }
}
