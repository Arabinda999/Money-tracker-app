import 'dart:async';
import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart' show Reminder;
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/home_summary.dart';
import '../../domain/models/roundup_reminder.dart';
import '../assets/assets_screen.dart';
import '../budgets/budgets_screen.dart';
import '../goals/roundup_providers.dart';
import '../home/home_providers.dart';
import '../home/home_screen.dart';
import '../home_widget/home_widget_providers.dart';
import '../home_widget/home_widget_service.dart';
import '../loans/loans_cards_screen.dart';
import '../quick_entry/quick_entry_sheet.dart';
import '../reminders/reminder_notifications.dart';
import '../reminders/reminders_providers.dart';
import '../reminders/reminders_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/sideload_update_notice.dart';
import '../settings/theme_controller.dart';
import '../sms_capture/sms_capture_providers.dart';
import '../transactions/transactions_screen.dart';
import '../voice_entry/voice_entry_sheet.dart';
import 'shell_providers.dart';

/// Bottom-nav destinations shared by [AppShell] and its layout regression
/// test. Six destinations must fit on a 360 dp phone without wrapping, so the
/// labels are kept short and the theme uses a compact label style.
@visibleForTesting
List<NavigationDestination> appNavDestinations(AppStrings s) => [
      NavigationDestination(
        icon: const Icon(Icons.home_outlined),
        selectedIcon: const Icon(Icons.home_rounded),
        label: s.navHome,
      ),
      NavigationDestination(
        icon: const Icon(Icons.receipt_long_outlined),
        selectedIcon: const Icon(Icons.receipt_long_rounded),
        label: s.navTransactions,
      ),
      NavigationDestination(
        icon: const Icon(Icons.donut_large_outlined),
        selectedIcon: const Icon(Icons.donut_large_rounded),
        label: s.navBudgets,
      ),
      NavigationDestination(
        icon: const Icon(Icons.account_balance_outlined),
        selectedIcon: const Icon(Icons.account_balance_rounded),
        label: s.navLoans,
      ),
      NavigationDestination(
        icon: const Icon(Icons.account_balance_wallet_outlined),
        selectedIcon: const Icon(Icons.account_balance_wallet_rounded),
        label: s.navAssets,
      ),
      NavigationDestination(
        icon: const Icon(Icons.insights_outlined),
        selectedIcon: const Icon(Icons.insights_rounded),
        label: s.navReports,
      ),
    ];

/// Bottom navigation: Home, Transactions, Budgets, Loans & Cards, Gold, Reports.
/// Settings lives behind the profile avatar on Home.
///
/// Also the app-wide reminder bridge: it keeps Android alarms in sync with the
/// reminder table and handles notification taps/actions (Snooze, Mark paid,
/// Open) even when they launch the app from a cold start.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const _screens = <Widget>[
    HomeScreen(),
    TransactionsScreen(),
    BudgetsScreen(),
    LoansCardsScreen(),
    AssetsScreen(),
    ReportsScreen(),
  ];

  StreamSubscription<ReminderNotificationEvent>? _events;
  bool _remindersOpen = false;
  AppLifecycleListener? _lifecycleListener;

  /// Drives the FAB press-morph micro-interaction.
  bool _fabPressed = false;

  /// Hide the FAB while the user scrolls down so it never covers content
  /// (e.g. the Dashboard card); bring it back on the next upward scroll.
  bool _fabVisible = true;

  bool _onScroll(ScrollNotification n) {
    // Only react to the outermost scrollable of the active tab.
    if (n.depth != 0) return false;
    final delta = n is ScrollUpdateNotification ? n.scrollDelta : null;
    if (delta != null && delta.abs() > 2) {
      final show = delta < 0;
      if (show != _fabVisible && mounted) {
        setState(() => _fabVisible = show);
      }
    }
    return false;
  }

  Future<void> _openQuickEntry() async {
    if (_fabPressed) return;
    setState(() => _fabPressed = true);
    try {
      await QuickEntrySheet.show(context);
    } finally {
      if (mounted) setState(() => _fabPressed = false);
    }
  }

  Future<void> _openVoiceEntry() async {
    if (_fabPressed) return;
    setState(() => _fabPressed = true);
    try {
      await showVoiceEntrySheet(context);
    } finally {
      if (mounted) setState(() => _fabPressed = false);
    }
  }

  /// Trigger SMS auto-scan if enabled. Runs in background, doesn't block UI.
  Future<void> _maybeAutoScan() async {
    if (!mounted) return;
    final settings = ref.read(themeControllerProvider);
    
    // Regular inbox scan (opt-in, runs at most once per cooldown)
    if (settings.smsAutoScan) {
      ref.invalidate(smsAutoScanProvider);
    }

    // Background capture drain (separate opt-in, drains native queue on resume)
    if (settings.smsBackgroundCapture) {
      ref.invalidate(smsBackgroundCaptureProvider);
    }
  }

  /// Push the current month summary to the Android home-screen widget.
  ///
  /// The widget is a glance surface only; failures are logged and never
  /// surfaced because the rest of the app must stay usable.
  Future<void> _publishWidget([HomeSummary? summary]) async {
    final data = summary ?? ref.read(homeSummaryProvider).asData?.value;
    if (data == null) return;
    final privacy = ref.read(themeControllerProvider).privacyMode;
    try {
      await ref.read(homeWidgetServiceProvider).publish(
            MoneyWidgetData.fromSummary(data, privacy: privacy),
          );
    } catch (e) {
      debugPrint('home widget publish failed: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    final scheduler = ref.read(reminderSchedulerProvider);
    _events = scheduler.events.listen(
      (event) => unawaited(_handleNotification(event)),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final launch = await scheduler.takeLaunchEvent();
      if (launch != null) await _handleNotification(launch);
      // If reminders were already loaded before the first frame, reconcile
      // once now; later table changes arrive through the listener in build().
      final rows = ref.read(remindersProvider).asData?.value;
      if (rows != null) {
        final privacy = ref.read(themeControllerProvider).privacyMode;
        await _syncReminders(rows, privacy);
      }
      // Reconcile the optional weekly round-up reminder with this week's plan.
      if (ref.read(prefsProvider).getBool(RoundUpReminder.prefsKeyEnabled) ??
          false) {
        unawaited(
          syncRoundUpReminder(
            ref,
            enabled: true,
            privacy: ref.read(themeControllerProvider).privacyMode,
          ),
        );
      }
      // First frame is a good moment to refresh the widget from cached state.
      await _publishWidget();
      // Sideload builds: one-time notice explaining key-matched updates.
      if (mounted) await maybeShowSideloadUpdateNotice(context, ref);
    });

    // Listen for app lifecycle to trigger SMS auto-scan on resume
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        _maybeAutoScan();
        unawaited(_publishWidget());
      },
    );
  }

  @override
  void dispose() {
    _events?.cancel();
    _lifecycleListener?.dispose();
    super.dispose();
  }

  Future<void> _syncReminders(List<Reminder> rows, bool privacy) async {
    final scheduler = ref.read(reminderSchedulerProvider);
    try {
      final enabled = await scheduler.areNotificationsEnabled();
      await scheduler.sync(
        rows,
        privacy: privacy,
        notificationsEnabled: enabled,
      );
    } catch (e) {
      debugPrint('reminder sync failed: $e');
    }
  }

  void _openReminders() {
    if (!mounted || _remindersOpen) return;
    _remindersOpen = true;
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(builder: (_) => const RemindersScreen()),
        )
        .whenComplete(() => _remindersOpen = false);
  }

  Future<void> _handleNotification(ReminderNotificationEvent event) async {
    if (!mounted) return;
    HapticFeedback.selectionClick();

    if (event.action == 'open') {
      _openReminders();
      return;
    }

    final repo = ref.read(reminderRepoProvider);
    final reminder = await repo.byId(event.reminderId);
    if (reminder == null || !mounted) return;

    if (event.action == 'snooze') {
      final until =
          await repo.snooze(reminder.id, const Duration(hours: 1));
      if (until == null || !mounted) return;
      showSnack(
        ScaffoldMessenger.of(context),
        snack(
          'Snoozed until '
          '${TimeOfDay.fromDateTime(until).format(context)}',
        ),
      );
      return;
    }

    if (event.action == 'mark_paid') {
      await repo.markHandled(reminder.id);
      if (!mounted) return;
      showSnack(
        ScaffoldMessenger.of(context),
        snack(
          reminder.repeat == RepeatKind.once
              ? 'Marked done'
              : 'Marked paid — next cycle scheduled',
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => repo.restore(reminder),
          ),
        ),
      );
    }
  }

  Widget _buildFab(BuildContext context, int index, AppStrings s) {
    switch (index) {
      case 3: // Loans
        return FloatingActionButton.extended(
          onPressed: () {
            HapticFeedback.mediumImpact();
            // TODO: show Loans chooser
          },
          label: Text(s.add),
          icon: const Icon(Icons.add),
        );
      case 4: // Assets
        return FloatingActionButton(
          onPressed: () {
            HapticFeedback.mediumImpact();
            // TODO: navigate to AssetEditor
          },
          tooltip: s.addAsset,
          child: const Icon(Icons.add),
        );
      case 2: // Budgets
        return FloatingActionButton(
          onPressed: () {
            HapticFeedback.mediumImpact();
            // TODO: navigate to BudgetEditor
          },
          tooltip: s.add,
          child: const Icon(Icons.add),
        );
      default:
        return GestureDetector(
          onLongPress: () {
            HapticFeedback.heavyImpact();
            _openVoiceEntry();
          },
          child: FloatingActionButton(
            onPressed: () {
              HapticFeedback.mediumImpact();
              _openQuickEntry();
            },
            tooltip: s.quickAddTooltip,
            child: const Icon(Icons.add, size: 30),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(tabIndexProvider);
    final privacy = ref.watch(
      themeControllerProvider.select((t) => t.privacyMode),
    );
    final s = AppStrings.of(context);

    // Reactivity channel for the scheduler: any reminder change (create, edit,
    // mark paid, delete, demo toggle, restore) re-reconciles Android alarms.
    ref.listen<AsyncValue<List<Reminder>>>(remindersProvider, (_, next) {
      final rows = next.asData?.value;
      if (rows != null) unawaited(_syncReminders(rows, privacy));
    });

    // Privacy mode changes how amounts read on lock-screen notifications.
    ref.listen<bool>(
      themeControllerProvider.select((t) => t.privacyMode),
      (previous, next) {
        final rows = ref.read(remindersProvider).asData?.value;
        if (rows != null && previous != next) {
          unawaited(_syncReminders(rows, next));
        }
        // Round-up prompts mask amounts and follow privacy changes too.
        if (previous != next &&
            (ref.read(prefsProvider).getBool(RoundUpReminder.prefsKeyEnabled) ??
                false)) {
          unawaited(syncRoundUpReminder(ref, enabled: true, privacy: next));
        }
        // The widget masks amounts in privacy mode; republish immediately.
        if (previous != next) unawaited(_publishWidget());
      },
    );

    // Keep the localised round-up prompt copy in the active language.
    ref.listen<String>(
      themeControllerProvider.select((t) => t.languageCode),
      (previous, next) {
        if (previous == next) return;
        if (ref.read(prefsProvider).getBool(RoundUpReminder.prefsKeyEnabled) ??
            false) {
          unawaited(
            syncRoundUpReminder(
              ref,
              enabled: true,
              privacy: ref.read(themeControllerProvider).privacyMode,
            ),
          );
        }
      },
    );

    // Keep the home-screen widget in sync with the month summary.
    ref.listen<AsyncValue<HomeSummary>>(homeSummaryProvider, (_, next) {
      final summary = next.asData?.value;
      if (summary != null) unawaited(_publishWidget(summary));
    });

    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: IndexedStack(
          index: index,
          children: _screens.asMap().entries.map((e) {
            return TickerMode(
              enabled: e.key == index,
              child: e.value,
            );
          }).toList(),
        ),
      ),
      floatingActionButton: AnimatedSlide(
        offset: Offset(0, _fabVisible ? 0 : 1.5),
        duration: AppMotion.maybe(context, AppMotion.standard),
        curve: AppMotion.springCurve,
        child: AnimatedOpacity(
          opacity: _fabVisible ? 1 : 0,
          duration: AppMotion.maybe(context, AppMotion.standard),
          child: AnimatedScale(
            scale: _fabPressed ? 0.9 : 1.0,
            duration: AppMotion.maybe(context, AppMotion.standard),
            curve: AppMotion.springCurve,
            child: _buildFab(context, index, s),
          ),
        ),
      ),
      bottomNavigationBar: AppBottomNav(
        selectedIndex: index,
        destinations: appNavDestinations(s),
        onSelected: (i) {
          HapticFeedback.selectionClick();
          ref.read(tabIndexProvider.notifier).goTo(i);
        },
      ),
    );
  }
}

/// Bottom navigation bar.
///
/// Material's [NavigationBar] renders each label with no `maxLines`, so on a
/// narrow phone with large text a long word wraps onto a second line and the
/// bar grows. This bar pins every label to one line and scales it down with a
/// [FittedBox] instead, which is what Bug 2 asks for.
class AppBottomNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<NavigationDestination> destinations;

  const AppBottomNav({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Semantics(
          role: SemanticsRole.tabBar,
          explicitChildNodes: true,
          container: true,
          child: SizedBox(
            height: 68,
            child: Row(
              children: [
                for (var i = 0; i < destinations.length; i++)
                  Expanded(
                    child: _AppNavItem(
                      destination: destinations[i],
                      selected: i == selectedIndex,
                      onTap: () => onSelected(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AppNavItem extends StatelessWidget {
  final NavigationDestination destination;
  final bool selected;
  final VoidCallback onTap;

  const _AppNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final color =
        selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    final icon = selected
        ? (destination.selectedIcon ?? destination.icon)
        : destination.icon;

    return Semantics(
      role: SemanticsRole.tab,
      selected: selected,
      button: true,
      label: destination.label,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: AppMotion.maybe(context, AppMotion.standard),
              curve: AppMotion.standardCurve,
              width: 56,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? scheme.secondaryContainer : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: IconTheme(
                data: IconThemeData(color: color, size: 24),
                child: icon,
              ),
            ),
            const SizedBox(height: 3),
            // One line, always: long labels shrink rather than wrap.
            SizedBox(
              height: 14,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  destination.label,
                  maxLines: 1,
                  softWrap: false,
                  style: textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
