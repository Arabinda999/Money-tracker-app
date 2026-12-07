import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/db/app_database.dart';
import '../../domain/models/enums.dart';

/// Avatar used on Home and Profile.
///
/// Order of preference: saved photo → chosen emoji → initial. The colour comes
/// from the profile (or the theme when unset), so the same person looks the
/// same everywhere.
class ProfileAvatar extends StatelessWidget {
  final Profile? profile;
  final String fallbackName;
  final double size;
  final String? heroTag;
  final bool showRing;
  const ProfileAvatar({
    super.key,
    required this.profile,
    required this.fallbackName,
    this.size = 44,
    this.heroTag,
    this.showRing = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final path = profile?.photoPath;
    final hasPhoto = path != null && path.isNotEmpty && File(path).existsSync();
    final emoji = profile?.avatarEmoji;
    final colorValue = profile?.avatarColorValue;
    final bg = colorValue == null
        ? scheme.primaryContainer
        : Color(colorValue);
    final fg = _readableOn(bg);

    Widget inner;
    if (hasPhoto) {
      inner = ClipOval(
        child: Image.file(
          File(path),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fallback(bg, fg, emoji),
        ),
      );
    } else {
      inner = _fallback(bg, fg, emoji);
    }

    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        border: showRing
            ? Border.all(color: scheme.surface, width: 2)
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: inner,
    );

    if (heroTag == null) return avatar;
    return Hero(tag: heroTag!, child: avatar);
  }

  Widget _fallback(Color bg, Color fg, String? emoji) {
    final text = (emoji != null && emoji.isNotEmpty)
        ? emoji
        : (fallbackName.trim().isEmpty
            ? 'A'
            : fallbackName.trim()[0].toUpperCase());
    return Container(
      color: bg,
      alignment: Alignment.center,
      child: Text(
        text,
        style: TextStyle(
          fontSize: size * (emoji == null ? 0.43 : 0.5),
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }

  static Color _readableOn(Color background) {
    // Relative luminance (sRGB approximation) picks black or white text.
    final l = 0.2126 * background.r + 0.7152 * background.g + 0.0722 * background.b;
    return l > 0.6 ? Colors.black87 : Colors.white;
  }
}

/// Preset avatar colours offered in the editor.
const kAvatarColors = <int>[
  0xFF5B63F3,
  0xFF2E9E6B,
  0xFFE4572E,
  0xFFE0A100,
  0xFF1B9AAA,
  0xFF8E6BBF,
  0xFFD81B60,
  0xFF455A64,
];

/// Emoji choices for people who prefer not to use a photo.
const kAvatarEmojis = <String>['😀', '🙂', '😎', '🧑‍💼', '👩‍💻', '🦁', '🌱', '⭐'];

/// Small helper for risk-profile labels.
String riskProfileLabel(RiskProfile r) => switch (r) {
      RiskProfile.conservative => 'Conservative',
      RiskProfile.balanced => 'Balanced',
      RiskProfile.aggressive => 'Aggressive',
    };
