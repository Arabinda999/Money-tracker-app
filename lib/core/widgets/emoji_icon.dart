import 'package:flutter/material.dart';

/// Maps the legacy emoji glyphs (still stored in `emoji` DB columns for
/// back-compat) to themeable Material Symbols Rounded icons.
///
/// Emoji render differently per OEM and cannot be tinted. The DB keeps the
/// emoji string so existing exports/imports and old rows keep working; only
/// the on-screen rendering switches to an icon. Call [emojiIcon] when you
/// need the [IconData] directly, or use [EmojiIcon] widget in a build.
IconData emojiIcon(String emoji) {
  switch (emoji) {
    // Expense categories.
    case '🍛':
      return Icons.restaurant_rounded;
    case '🛒':
      return Icons.shopping_cart_rounded;
    case '🛺':
      return Icons.local_taxi_rounded;
    case '🏠':
      return Icons.home_rounded;
    case '💡':
      return Icons.lightbulb_rounded;
    case '📱':
      return Icons.phone_android_rounded;
    case '🛍️':
      return Icons.shopping_bag_rounded;
    case '💊':
      return Icons.medical_services_rounded;
    case '📚':
      return Icons.school_rounded;
    case '🎬':
      return Icons.movie_rounded;
    case '✈️':
      return Icons.flight_rounded;
    case '🛡️':
      return Icons.shield_rounded;
    case '📈':
      return Icons.trending_up_rounded;
    case '🎁':
      return Icons.card_giftcard_rounded;
    case '💇':
      return Icons.content_cut_rounded;
    case '🧾':
      return Icons.receipt_long_rounded;
    case '✨':
      return Icons.auto_awesome_rounded;

    // Income categories.
    case '💼':
      return Icons.work_rounded;
    case '🏪':
      return Icons.storefront_rounded;
    case '💻':
      return Icons.laptop_mac_rounded;
    case '🔁':
      return Icons.replay_rounded;
    case '➕':
      return Icons.add_circle_rounded;

    // Accounts.
    case '💵':
      return Icons.payments_rounded;
    case '💳':
      return Icons.credit_card_rounded;
    case '👛':
      return Icons.account_balance_wallet_rounded;

    // Assets / gold.
    case '🥇':
      return Icons.savings_rounded;
    case '🪙':
      return Icons.paid_rounded;
    case '📊':
      return Icons.bar_chart_rounded;
    case '🏤':
      return Icons.local_post_office_rounded;
    case '📜':
      return Icons.description_rounded;
    case '🚗':
      return Icons.directions_car_rounded;
    case '₿':
      return Icons.currency_bitcoin_rounded;
    case '☂️':
      return Icons.umbrella_rounded;
    case '🤝':
      return Icons.handshake_rounded;
    case '📦':
      return Icons.inventory_2_rounded;

    default:
      return Icons.category_rounded;
  }
}

/// Themeable Material icon for a category/account [emoji]. Falls back to a
/// generic category icon for emoji the map does not know.
class EmojiIcon extends StatelessWidget {
  final String emoji;
  final double size;
  final Color? color;
  const EmojiIcon(this.emoji, {super.key, this.size = 18, this.color});

  @override
  Widget build(BuildContext context) {
    return Icon(emojiIcon(emoji), size: size, color: color);
  }
}
