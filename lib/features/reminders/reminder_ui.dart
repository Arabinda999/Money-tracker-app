import '../../core/i18n/app_strings.dart';
import '../../domain/models/enums.dart';

extension ReminderKindUi on ReminderKind {
  String label(AppStrings t) => switch (this) {
        ReminderKind.loanEmi => t.billKindEmi,
        ReminderKind.cardDue => t.reminderKindCreditCardBill,
        ReminderKind.cardStatement => t.reminderKindCardStatement,
        ReminderKind.rent => t.reminderKindRent,
        ReminderKind.bill => t.reminderKindBill,
        ReminderKind.subscription => t.reminderKindSubscription,
        ReminderKind.insurance => t.reminderKindInsurance,
        ReminderKind.sip => t.reminderKindSip,
        ReminderKind.custom => t.netWorthCustom,
      };

  String get emoji => switch (this) {
        ReminderKind.loanEmi => '🏦',
        ReminderKind.cardDue => '💳',
        ReminderKind.cardStatement => '🧾',
        ReminderKind.rent => '🏠',
        ReminderKind.bill => '💡',
        ReminderKind.subscription => '📱',
        ReminderKind.insurance => '🛡️',
        ReminderKind.sip => '📈',
        ReminderKind.custom => '🔔',
      };
}

extension RepeatKindUi on RepeatKind {
  String label(AppStrings t) => switch (this) {
        RepeatKind.once => t.repeatOnce,
        RepeatKind.monthly => t.repeatEveryMonth,
        RepeatKind.untilPaid => t.repeatUntilPaid,
      };

  String shortLabel(AppStrings t) => switch (this) {
        RepeatKind.once => t.repeatOneTime,
        RepeatKind.monthly => t.monthly,
        RepeatKind.untilPaid => t.repeatUntilPaid,
      };
}
