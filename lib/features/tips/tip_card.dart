import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../domain/models/enums.dart';
import '../quick_entry/quick_entry_sheet.dart';
import '../reminders/reminders_screen.dart';
import '../shell/shell_providers.dart';
import 'tip_icons.dart';
import 'tip_share.dart';
import 'tips_catalog.dart';
import 'tips_controller.dart';
import 'tips_models.dart';

/// Home-screen tip card host. Owns the rotation triggers that are tied to the
/// widget lifecycle: cold start (once per session), app resume after 4 hours,
/// and a periodic 4-hour timer while the app stays open. Pull-to-refresh, tap
/// and the "Next tip" button call the controller directly.
class TipCardHost extends ConsumerStatefulWidget {
  const TipCardHost({super.key});

  @override
  ConsumerState<TipCardHost> createState() => _TipCardHostState();
}

class _TipCardHostState extends ConsumerState<TipCardHost> {
  static const _tick = Duration(minutes: 15);

  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_tick, (_) {
      if (!mounted) return;
      unawaited(ref.read(tipsControllerProvider.notifier).maybeRotate());
    });
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        unawaited(ref.read(tipsControllerProvider.notifier).maybeRotate());
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(tipsControllerProvider);
    final catalog = ref.watch(tipsCatalogProvider).asData?.value;
    if (state.ready &&
        state.enabled &&
        !ref.read(tipsControllerProvider.notifier).openedThisSession) {
      // Cold-open rotation, once per session. Scheduled from build so it
      // retries after the async catalog finishes loading even when a saved
      // tip from the previous run is already in prefs.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(ref.read(tipsControllerProvider.notifier).rotateOnOpen());
      });
    }
    if (!state.ready || !state.enabled || state.tip == null || catalog == null) {
      return const SizedBox.shrink();
    }
    final tip = state.tip!;
    final category = catalog.category(tip.category);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) =>
          FadeTransition(opacity: animation, child: child),
      child: TipCardView(
        key: ValueKey('tip-card-${tip.id}-${state.lang}'),
        tip: tip,
        category: category,
        state: state,
      ),
    );
  }
}

/// The visible tip card. Exposed so widget tests and the share preview can
/// build it directly with a fixed state.
class TipCardView extends ConsumerWidget {
  final Tip tip;
  final TipCategory? category;
  final TipsViewState state;

  const TipCardView({
    super.key,
    required this.tip,
    required this.category,
    required this.state,
  });

  Future<void> _next(WidgetRef ref) async {
    HapticFeedback.selectionClick();
    await ref.read(tipsControllerProvider.notifier).next();
  }

  void _runAction(BuildContext context, WidgetRef ref, TipAction action) {
    HapticFeedback.selectionClick();
    final tabs = ref.read(tabIndexProvider.notifier);
    switch (action.type) {
      case 'budget':
        tabs.goTo(2);
      case 'loans':
        tabs.goTo(3);
      case 'assets':
        tabs.goTo(4);
      case 'reports':
        tabs.goTo(5);
      case 'transactions':
        tabs.goTo(1);
      case 'reminder':
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const RemindersScreen()),
        );
      case 'quick_add':
        unawaited(QuickEntrySheet.show(context, initialKind: TxKind.expense));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    final lang = state.lang;
    final catLabel = category?.labelFor(lang) ?? '';
    final text = tip.textFor(lang);
    final favorite = state.isFavorite;
    final action = tip.action;

    // Fixed height for a calm rotation, growing with clamped accessibility
    // text so 200% font at 360 dp never clips the tip.
    final rawScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final clamped = rawScale.clamp(1.0, 1.35).toDouble();
    final height = 178.0 + (clamped - 1.0) * 44.0;

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.35,
      child: Container(
        height: height,
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: 0.38),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      tipIcon(category?.iconName),
                      size: 16,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      catLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  if (state.contextual && tip.condition != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        s.text('tipsForYou'),
                        maxLines: 1,
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  const SizedBox(width: 2),
                  _TipIconButton(
                    tooltip: s.text(
                      favorite ? 'tipsBookmarkRemove' : 'tipsBookmarkAdd',
                    ),
                    icon: favorite
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    color: favorite ? scheme.primary : scheme.onSurfaceVariant,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        ref.read(tipsControllerProvider.notifier).toggleFavorite(
                              tip.id,
                            ),
                      );
                    },
                  ),
                  _TipIconButton(
                    tooltip: s.text('tipsShare'),
                    icon: Icons.ios_share_rounded,
                    color: scheme.onSurfaceVariant,
                    onPressed: () => _share(context, s, lang),
                  ),
                  _TipIconButton(
                    tooltip: s.text('tipsSettingsTooltip'),
                    icon: Icons.tune_rounded,
                    color: scheme.onSurfaceVariant,
                    onPressed: () => showTipSettingsSheet(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Expanded(
              child: Semantics(
                key: const ValueKey('tip-body'),
                button: true,
                label: catLabel.isEmpty ? text : '$catLabel. $text',
                hint: s.text('tipsCardHint'),
                child: InkWell(
                  onTap: () => _next(ref),
                  excludeFromSemantics: true,
                  borderRadius: BorderRadius.circular(10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      text,
                      key: ValueKey('tip-text-${tip.id}-$lang'),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 14.2,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: action == null
                          ? const SizedBox.shrink()
                          : _ActionChipButton(
                              label: action.labelFor(lang),
                              onPressed: () => _runAction(context, ref, action),
                            ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _next(ref),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(
                      s.text('tipsNext'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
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

  Future<void> _share(
    BuildContext context,
    AppStrings strings,
    String lang,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await shareTipAsImage(
        context: context,
        tip: tip,
        category: category,
        lang: lang,
        strings: strings,
      );
    } catch (_) {
      showSnack(messenger, snack(strings.text('tipsShareFailed')));
    }
  }
}

class _TipIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  const _TipIconButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 19),
      color: color,
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

class _ActionChipButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  const _ActionChipButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: scheme.primary.withValues(alpha: 0.12),
        foregroundColor: scheme.primary,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Opens the subtle "Money tips" settings sheet (off / language / categories).
Future<void> showTipSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => const TipSettingsSheet(),
  );
}

class TipSettingsSheet extends ConsumerWidget {
  const TipSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    final state = ref.watch(tipsControllerProvider);
    final catalog = ref.watch(tipsCatalogProvider).asData?.value;
    if (!state.ready || catalog == null) {
      return const SizedBox(
        height: 180,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final controller = ref.read(tipsControllerProvider.notifier);
    final langs = <(String, String)>[
      (kTipLangAuto, s.text('tipsLangAuto')),
      ('en', s.text('tipsLangEnglish')),
      ('hi', s.text('tipsLangHindi')),
      ('or', s.text('tipsLangOdia')),
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.text('tipsSettingsTitle'),
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              s.text('tipsSettingsSubtitle'),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              key: const ValueKey('tips-enabled-switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                s.text('tipsEnabled'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              value: state.enabled,
              onChanged: (v) => unawaited(controller.setEnabled(v)),
            ),
            const Divider(height: 20),
            Text(
              s.text('tipsLanguage'),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, label) in langs)
                  ChoiceChip(
                    key: ValueKey('tip-lang-$value'),
                    label: Text(label),
                    selected: state.languageSetting == value,
                    onSelected: (_) => unawaited(controller.setLanguage(value)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 20),
            Text(
              s.text('tipsCategories'),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              s.text('tipsCategoriesHint'),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in catalog.categories)
                  FilterChip(
                    key: ValueKey('tip-cat-${cat.id}'),
                    avatar: Icon(
                      tipIcon(cat.iconName),
                      size: 16,
                      color: scheme.primary,
                    ),
                    label: Text(cat.labelFor(state.lang)),
                    selected: state.categories.contains(cat.id),
                    onSelected: (selected) {
                      final next = {...state.categories};
                      if (selected) {
                        next.add(cat.id);
                      } else if (next.length > 1) {
                        next.remove(cat.id);
                      }
                      unawaited(controller.setCategories(next));
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
