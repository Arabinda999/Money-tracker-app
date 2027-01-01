import 'package:flutter/material.dart';

/// Maps the legacy emoji glyphs (still stored in `emoji` DB columns for
/// back-compat) to themeable Material Symbols Rounded icons.
///
/// Emoji render differently per OEM and cannot be tinted. The DB keeps the
/// emoji string so existing exports/imports and old rows keep working; only
/// the on-screen rendering switches to an icon.
///
/// A few glyphs are shared by different default entries (for example `🏦` is
/// used by EMI & Loans, UPI / Bank and Interest & Dividends), so callers that
/// know the label should call [entityIcon] instead of [emojiIcon]; the label
/// disambiguates the shared glyphs and guarantees every default entry gets its
/// own icon. Unknown glyphs are mapped through a stable hash into a pool of
/// distinct icons rather than all collapsing to one generic icon.
IconData emojiIcon(String emoji, {String? label}) => entityIcon(emoji, label: label);

/// Label-aware icon resolver for categories, accounts and other entities.
IconData entityIcon(String emoji, {String? label}) {
  final glyph = emoji.trim();
  if (glyph == '🏦') {
    final l = (label ?? '').toLowerCase();
    if (l.contains('emi') || l.contains('loan')) return Icons.request_quote_rounded;
    if (l.contains('interest') || l.contains('dividend')) {
      return Icons.percent_rounded;
    }
    return Icons.account_balance_rounded;
  }
  final known = _emojiIcons[glyph];
  if (known != null) return known;
  // Variation-selector tolerant lookup (e.g. "🛍" vs "🛍️").
  final stripped = glyph.replaceAll('\uFE0F', '');
  final knownStripped = _emojiIcons[stripped];
  if (knownStripped != null) return knownStripped;
  return _fallbackIcon(glyph.isEmpty ? (label ?? '') : glyph);
}

const _fallbackPool = <IconData>[
  Icons.category_rounded,
  Icons.label_rounded,
  Icons.bookmark_rounded,
  Icons.star_rounded,
  Icons.pets_rounded,
  Icons.spa_rounded,
  Icons.sports_esports_rounded,
  Icons.local_florist_rounded,
  Icons.palette_rounded,
  Icons.campaign_rounded,
  Icons.psychology_rounded,
  Icons.explore_rounded,
];

IconData _fallbackIcon(String key) {
  if (key.isEmpty) return Icons.category_rounded;
  var hash = 0;
  for (final unit in key.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return _fallbackPool[hash % _fallbackPool.length];
}

const _emojiIcons = <String, IconData>{
  // Expense categories.
  '🍛': Icons.restaurant_rounded,
  '🛒': Icons.shopping_cart_rounded,
  '🛺': Icons.local_taxi_rounded,
  '🏠': Icons.home_rounded,
  '💡': Icons.lightbulb_rounded,
  '📱': Icons.phone_android_rounded,
  '🛍️': Icons.shopping_bag_rounded,
  '💊': Icons.medical_services_rounded,
  '📚': Icons.school_rounded,
  '🎬': Icons.movie_rounded,
  '✈️': Icons.flight_rounded,
  '🛡️': Icons.shield_rounded,
  '📈': Icons.trending_up_rounded,
  '🎁': Icons.card_giftcard_rounded,
  '💇': Icons.content_cut_rounded,
  '🧾': Icons.receipt_long_rounded,
  '✨': Icons.auto_awesome_rounded,

  // Income categories.
  '💼': Icons.work_rounded,
  '🏪': Icons.storefront_rounded,
  '💻': Icons.laptop_mac_rounded,
  '🔁': Icons.replay_rounded,
  '➕': Icons.add_circle_rounded,

  // Accounts.
  '💵': Icons.payments_rounded,
  '💳': Icons.credit_card_rounded,
  '👛': Icons.account_balance_wallet_rounded,
  '💰': Icons.savings_rounded,

  // Assets / gold / goals.
  '🥇': Icons.workspace_premium_rounded,
  '🪙': Icons.paid_rounded,
  '📊': Icons.bar_chart_rounded,
  '🏤': Icons.local_post_office_rounded,
  '📜': Icons.description_rounded,
  '📄': Icons.article_rounded,
  '🚗': Icons.directions_car_rounded,
  '₿': Icons.currency_bitcoin_rounded,
  '☂️': Icons.umbrella_rounded,
  '🤝': Icons.handshake_rounded,
  '📦': Icons.inventory_2_rounded,
  '🎯': Icons.flag_rounded,
  '🎓': Icons.cast_for_education_rounded,
  '💍': Icons.diamond_rounded,
  '🌱': Icons.eco_rounded,
  '🛟': Icons.support_rounded,
  '🏷️': Icons.sell_rounded,
  '💸': Icons.currency_rupee_rounded,
  '⭐': Icons.star_rounded,

  // Reminders / status / misc.
  '🔔': Icons.notifications_rounded,
  '📅': Icons.calendar_month_rounded,
  '🗓️': Icons.event_rounded,
  '⚡': Icons.bolt_rounded,
  '🔒': Icons.lock_rounded,
  '✅': Icons.check_circle_rounded,
  '❔': Icons.help_outline_rounded,
  '↺': Icons.autorenew_rounded,
  '↻': Icons.sync_rounded,
  '⇄': Icons.swap_horiz_rounded,
  '💬': Icons.chat_bubble_rounded,
  '👩‍💻': Icons.code_rounded,
  '🧑‍💼': Icons.badge_rounded,
  '🦁': Icons.pets_rounded,
  '😀': Icons.sentiment_satisfied_rounded,
  '🙂': Icons.sentiment_satisfied_alt_rounded,
  '😎': Icons.sentiment_very_satisfied_rounded,
  '🤷': Icons.help_rounded,
};

/// Curated glyphs offered by the custom category/account icon picker. Every
/// glyph here resolves to its own icon through [entityIcon].
const List<String> kEntityEmojiChoices = <String>[
  '🍛', '🛒', '🛺', '🏠', '💡', '📱', '🛍️', '💊',
  '📚', '🎬', '✈️', '🛡️', '📈', '🎁', '💇', '🧾',
  '✨', '💼', '🏪', '💻', '🔁', '➕', '💵', '🏦',
  '💳', '👛', '💰', '🥇', '🪙', '📊', '🏤', '📜',
  '🚗', '₿', '☂️', '🤝', '📦', '🎯', '🎓', '💍',
  '🌱', '🛟', '🏷️', '💸', '⭐', '🔔', '📅', '⚡',
];

/// Themeable Material icon for a category/account [emoji]. Falls back to a
/// distinct icon for glyphs the map does not know.
class EmojiIcon extends StatelessWidget {
  final String emoji;
  final double size;
  final Color? color;

  /// Optional entity name; disambiguates glyphs shared by several defaults
  /// (see [entityIcon]).
  final String? label;

  const EmojiIcon(
    this.emoji, {
    super.key,
    this.size = 18,
    this.color,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Icon(
      entityIcon(emoji, label: label),
      size: size,
      color: color,
    );
  }
}
