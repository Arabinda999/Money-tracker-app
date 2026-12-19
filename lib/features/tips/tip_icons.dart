import 'package:flutter/material.dart';

/// Maps catalog icon names (stored as strings in JSON) to Material icons.
IconData tipIcon(String? name) => switch (name) {
      'savings' => Icons.savings_outlined,
      'pie_chart' => Icons.pie_chart_outline_rounded,
      'shopping_bag' => Icons.shopping_bag_outlined,
      'account_balance' => Icons.account_balance_outlined,
      'credit_card' => Icons.credit_card_rounded,
      'health_and_safety' => Icons.health_and_safety_outlined,
      'trending_up' => Icons.trending_up_rounded,
      'paid' => Icons.paid_outlined,
      'shield' => Icons.shield_outlined,
      'celebration' => Icons.celebration_outlined,
      'family_restroom' => Icons.family_restroom_rounded,
      'flag' => Icons.flag_outlined,
      'emoji_events' => Icons.emoji_events_outlined,
      'phone_android' => Icons.phone_android_rounded,
      'verified_user' => Icons.verified_user_outlined,
      'receipt_long' => Icons.receipt_long_outlined,
      'temple_hindu' => Icons.temple_hindu_rounded,
      'lightbulb' => Icons.lightbulb_outline_rounded,
      'payments' => Icons.payments_outlined,
      'local_offer' => Icons.local_offer_outlined,
      _ => Icons.lightbulb_outline_rounded,
    };
