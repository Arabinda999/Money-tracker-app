import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/widgets/common.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/bill_calendar.dart';
import '../settings/theme_controller.dart';
import 'bill_calendar_providers.dart';

/// Read-only month view of EMIs, unpaid card bills and active reminders
/// (roadmap B3). Entry points: the Home "Upcoming" header and empty state.
class BillCalendarScreen extends ConsumerStatefulWidget {
  const BillCalendarScreen({super.key});

  @override
  ConsumerState<BillCalendarScreen> createState() => _BillCalendarScreenState();
}

class _BillCalendarScreenState extends ConsumerState<BillCalendarScreen> {
  late DateTime _month;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
    _selectedDay = DateTime(now.year, now.month, now.day);
  }

  void _shiftMonth(int delta) {
    final now = DateTime.now();
    final next = DateTime(_month.year, _month.month + delta, 1);
    setState(() {
      _month = next;
      _selectedDay = (next.year == now.year && next.month == now.month)
          ? DateTime(now.year, now.month, now.day)
          : next;
    });
    HapticFeedback.selectionClick();
  }

  void _select(DateTime day) {
    setState(() => _selectedDay = day);
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final async = ref.watch(billCalendarProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return Scaffold(
      appBar: AppBar(title: Text(t.billCalendarTitle)),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(t.billCalendarLoadFailed, textAlign: TextAlign.center),
          ),
        ),
        data: (calendar) {
          final entries = calendar.forDay(_selectedDay);
          final monthEmpty = calendar.forMonth(_month).isEmpty;
          final selectedOverdue = _selectedDay.isBefore(today);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(
                t.billCalendarIntro,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              _BillMonthGrid(
                month: _month,
                selected: _selectedDay,
                today: today,
                calendar: calendar,
                onPrev: () => _shiftMonth(-1),
                onNext: () => _shiftMonth(1),
                onSelect: _select,
              ),
              const SizedBox(height: 14),
              SectionHeader(
                _selectedDay == today
                    ? t.billCalendarToday(AppDate.fmtDate(_selectedDay))
                    : t.billCalendarOn(AppDate.fmtDate(_selectedDay)),
              ),
              if (entries.isNotEmpty)
                for (final entry in entries)
                  _BillRow(entry: entry, overdue: selectedOverdue)
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    monthEmpty
                        ? t.billCalendarEmptyMonth
                        : t.billCalendarNothingOnDay,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _BillMonthGrid extends StatelessWidget {
  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final BillCalendar calendar;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<DateTime> onSelect;

  const _BillMonthGrid({
    required this.month,
    required this.selected,
    required this.today,
    required this.calendar,
    required this.onPrev,
    required this.onNext,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final weeks = BillCalendar.gridFor(month);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: t.billCalendarPrevMonth,
                onPressed: onPrev,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  AppDate.fmtMonthYear(month),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              IconButton(
                tooltip: t.billCalendarNextMonth,
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          Row(
            children: [
              for (final w in AppDate.weekdaysShort)
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          for (final week in weeks)
            Row(
              children: [
                for (final day in week)
                  Expanded(
                    child: day == null
                        ? const SizedBox(height: 54)
                        : _DayCell(
                            day: day,
                            calendar: calendar,
                            selected: selected,
                            today: today,
                            onTap: () => onSelect(day),
                          ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  final DateTime day;
  final BillCalendar calendar;
  final DateTime selected;
  final DateTime today;
  final VoidCallback onTap;

  const _DayCell({
    required this.day,
    required this.calendar,
    required this.selected,
    required this.today,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final count = calendar.forDay(day).length;
    final overdue = count > 0 && day.isBefore(today);
    final isSelected = day == selected;
    final isToday = day == today;
    final label =
        '${AppDate.fmtDate(day)}: '
        '${count == 0 ? t.billDayNone : t.billDayHas(count)}';
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: SizedBox(
          height: 54,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected
                      ? scheme.primary
                      : isToday
                      ? scheme.primaryContainer
                      : null,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected || isToday
                        ? FontWeight.w800
                        : FontWeight.w500,
                    color: isSelected
                        ? scheme.onPrimary
                        : isToday
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              if (count > 0)
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: overdue ? AppColors.danger : scheme.primary,
                    shape: BoxShape.circle,
                  ),
                )
              else
                const SizedBox(height: 5),
            ],
          ),
        ),
      ),
    );
  }
}

class _BillRow extends ConsumerWidget {
  final BillEntry entry;
  final bool overdue;
  const _BillRow({required this.entry, required this.overdue});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final kindLabel = switch (entry.kind) {
      BillKind.emi => t.billKindEmi,
      BillKind.card => t.billKindCard,
      BillKind.reminder => t.billKindReminder,
    };
    final amount = entry.amountMinor > 0
        ? (privacy ? '₹••••' : Money.inr(entry.amountMinor))
        : null;
    final subtitle = overdue ? '$kindLabel · ${t.billOverdue}' : kindLabel;
    final icon = switch (entry.kind) {
      BillKind.emi => Icons.account_balance_outlined,
      BillKind.card => Icons.credit_card_rounded,
      BillKind.reminder => Icons.notifications_active_outlined,
    };
    final accent = overdue ? AppColors.danger : scheme.primary;
    final label = [
      entry.title,
      kindLabel,
      if (overdue) t.billOverdue,
      ?amount,
    ].join(', ');
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.13),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      entry.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        height: 1.25,
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: overdue
                          ? AppColors.danger
                          : scheme.onSurfaceVariant,
                      fontSize: 11.5,
                      fontWeight: overdue ? FontWeight.w600 : FontWeight.w400,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
            if (amount != null) ...[
              const SizedBox(width: 8),
              Flexible(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    amount,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: overdue ? AppColors.danger : scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
