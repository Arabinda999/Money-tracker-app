import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../domain/models/enums.dart';

/// Display labels for mandate frequencies, shared by the tracker and editor.
extension MandateFrequencyUi on MandateFrequency {
  String label(AppStrings t) => switch (this) {
    MandateFrequency.monthly => t.upiMandatesFrequencyMonthly,
    MandateFrequency.quarterly => t.upiMandatesFrequencyQuarterly,
    MandateFrequency.halfYearly => t.upiMandatesFrequencyHalfYearly,
    MandateFrequency.yearly => t.upiMandatesFrequencyYearly,
  };
}

/// Amount string honoring privacy mode ("₹••••" hides every amount, including
/// TalkBack labels). Returns null when the mandate has no amount set.
String? mandateAmountText(int amountMinor, {required bool privacy}) {
  if (amountMinor <= 0) return null;
  return privacy ? '₹••••' : Money.inr(amountMinor);
}
