import '../../domain/models/enums.dart';

extension ReminderKindUi on ReminderKind {
  String get label => switch (this) {
        ReminderKind.loanEmi => 'Loan EMI',
        ReminderKind.cardDue => 'Credit card bill',
        ReminderKind.cardStatement => 'Card statement',
        ReminderKind.rent => 'Rent',
        ReminderKind.bill => 'Bill',
        ReminderKind.subscription => 'Subscription',
        ReminderKind.insurance => 'Insurance',
        ReminderKind.sip => 'SIP / investment',
        ReminderKind.custom => 'Custom',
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
  String get label => switch (this) {
        RepeatKind.once => 'Once',
        RepeatKind.monthly => 'Every month',
        RepeatKind.untilPaid => 'Until paid',
      };

  String get shortLabel => switch (this) {
        RepeatKind.once => 'One-time',
        RepeatKind.monthly => 'Monthly',
        RepeatKind.untilPaid => 'Until paid',
      };
}
