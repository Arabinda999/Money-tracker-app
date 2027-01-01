import 'dart:io';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/profile_avatar.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../backup/backup_sheet.dart';
import '../data/delete_all_data_service.dart';
import '../import/csv_import_sheet.dart';
import '../import/pdf_import_sheet.dart';
import '../onboarding/bootstrap_provider.dart';
import '../reminders/reminders_providers.dart';
import '../reports/export_service.dart';
import '../reports/export_sheet.dart';
import '../security/security_settings.dart';
import '../settings/language_controller.dart';
import '../settings/theme_controller.dart';

String _riskLabel(AppStrings s, RiskProfile r) => switch (r) {
  RiskProfile.conservative => s.text('riskConservative'),
  RiskProfile.balanced => s.text('riskBalanced'),
  RiskProfile.aggressive => s.text('riskAggressive'),
};

/// Profile page: avatar hero navigation, photo picker/crop, money profile,
/// insights, preferences, validation, unsaved-changes protection.
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _nicknameCtrl = TextEditingController();
  final _taglineCtrl = TextEditingController();
  final _incomeCtrl = TextEditingController();
  final _incomeDayCtrl = TextEditingController();
  final _currencyCtrl = TextEditingController();

  String? _photoPath;
  String? _avatarEmoji;
  int? _avatarColorValue;
  RiskProfile _riskProfile = RiskProfile.balanced;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final profile = await ref.read(profileRepoProvider).current();
    if (profile == null) return;
    if (!mounted) return;
    setState(() {
      _nameCtrl.text = profile.name;
      _nicknameCtrl.text = profile.nickname ?? '';
      _taglineCtrl.text = profile.tagline ?? '';
      _incomeCtrl.text = profile.monthlyIncomeMinor > 0
          ? Money.paiseToRupeesString(profile.monthlyIncomeMinor)
          : '';
      _incomeDayCtrl.text = profile.incomeDay.toString();
      _currencyCtrl.text = profile.currency;
      _photoPath = profile.photoPath;
      _avatarEmoji = profile.avatarEmoji;
      _avatarColorValue = profile.avatarColorValue;
      _riskProfile = profile.riskProfile;
      _dirty = false;
    });
  }

  void _markDirty() => setState(() => _dirty = true);

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nicknameCtrl.dispose();
    _taglineCtrl.dispose();
    _incomeCtrl.dispose();
    _incomeDayCtrl.dispose();
    _currencyCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final s = AppStrings.of(context);
    final picker = ImagePicker();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text(s.text('chooseFromGallery')),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: Text(s.text('takePhoto')),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final xfile = await picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (xfile == null) return;

    // Save to app-private directory
    final dir = await getApplicationDocumentsDirectory();
    final fileName = 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final saved = await File(xfile.path).copy('${dir.path}/$fileName');

    if (!mounted) return;
    setState(() {
      _photoPath = saved.path;
      _markDirty();
    });
    showSnack(ScaffoldMessenger.of(context), snack(s.text('photoUpdated')));
  }

  Future<void> _removePhoto() async {
    final s = AppStrings.of(context);
    if (_photoPath != null) {
      try {
        await File(_photoPath!).delete();
      } catch (_) {
        // Ignore deletion errors
      }
    }
    if (!mounted) return;
    setState(() {
      _photoPath = null;
      _markDirty();
    });
    showSnack(ScaffoldMessenger.of(context), snack(s.text('photoRemoved')));
  }

  Future<void> _pickEmoji() async {
    final emoji = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => _EmojiPickerSheet(current: _avatarEmoji),
    );
    if (emoji != null && emoji != _avatarEmoji) {
      setState(() {
        _avatarEmoji = emoji.isEmpty ? null : emoji;
        _photoPath = null; // emoji clears photo
        _markDirty();
      });
    }
  }

  Future<void> _pickColor() async {
    final color = await showModalBottomSheet<int>(
      context: context,
      builder: (_) => _ColorPickerSheet(current: _avatarColorValue),
    );
    if (color != null && color != _avatarColorValue) {
      setState(() {
        _avatarColorValue = color;
        _markDirty();
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final s = AppStrings.of(context);

    final repo = ref.read(profileRepoProvider);
    final existing = await repo.current();
    if (existing == null) return;

    final profile = existing.copyWith(
      name: _nameCtrl.text.trim(),
      nickname: Value(
        _nicknameCtrl.text.trim().isEmpty ? null : _nicknameCtrl.text.trim(),
      ),
      tagline: Value(
        _taglineCtrl.text.trim().isEmpty ? null : _taglineCtrl.text.trim(),
      ),
      monthlyIncomeMinor: _incomeCtrl.text.isEmpty
          ? 0
          : Money.rupeesStringToPaise(_incomeCtrl.text),
      incomeDay: int.tryParse(_incomeDayCtrl.text) ?? 1,
      currency: _currencyCtrl.text.isEmpty ? 'INR' : _currencyCtrl.text,
      photoPath: Value(_photoPath),
      avatarEmoji: Value(_avatarEmoji),
      avatarColorValue: Value(_avatarColorValue),
      riskProfile: _riskProfile,
      updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
    );

    await repo.save(profile);
    if (!mounted) return;
    ref.invalidate(profileProvider);
    _dirty = false;
    showSnack(ScaffoldMessenger.of(context), snack(s.text('profileSaved')));
  }

  Future<bool> _onWillPop() async {
    final s = AppStrings.of(context);
    if (!_dirty) return true;
    final shouldLeave = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(s.unsavedChanges),
        content: Text(s.unsavedChangesBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.stay),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.leaveAnyway),
          ),
        ],
      ),
    );
    return shouldLeave ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).value;
    final s = AppStrings.of(context);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) {
          final shouldLeave = await _onWillPop();
          if (shouldLeave && context.mounted) Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.profileTitle),
          actions: [
            if (_dirty) TextButton(onPressed: _save, child: Text(s.save)),
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Avatar hero section
              _AvatarSection(
                profile: profile,
                photoPath: _photoPath,
                avatarEmoji: _avatarEmoji,
                avatarColorValue: _avatarColorValue,
                onPickPhoto: _pickPhoto,
                onRemovePhoto: _removePhoto,
                onPickEmoji: _pickEmoji,
                onPickColor: _pickColor,
              ),
              const SizedBox(height: 24),

              // Personal profile
              _SectionHeader(title: s.text('personalProfileTitle')),
              const SizedBox(height: 8),
              TextFormField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: s.text('nameRequiredLabel'),
                  hintText: s.text('nameHint'),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? s.text('nameRequiredError')
                    : null,
                onChanged: (_) => _markDirty(),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nicknameCtrl,
                decoration: InputDecoration(
                  labelText: s.nickname,
                  hintText: s.text('nicknameHint'),
                ),
                onChanged: (_) => _markDirty(),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _taglineCtrl,
                decoration: InputDecoration(
                  labelText: s.tagline,
                  hintText: s.text('taglineHint'),
                ),
                maxLines: 2,
                onChanged: (_) => _markDirty(),
              ),
              const SizedBox(height: 24),

              // Money profile
              _SectionHeader(title: s.moneyProfile),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _incomeCtrl,
                      decoration: InputDecoration(
                        labelText: s.monthlyIncome,
                        hintText: '₹50,000',
                        prefixText: '₹ ',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (v) {
                        if (v != null && v.isNotEmpty) {
                          final parsed = double.tryParse(v.replaceAll(',', ''));
                          if (parsed == null || parsed < 0) {
                            return s.text('enterValidAmount');
                          }
                        }
                        return null;
                      },
                      onChanged: (_) => _markDirty(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _incomeDayCtrl,
                      decoration: InputDecoration(
                        labelText: s.incomeDay,
                        hintText: '1–31',
                      ),
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        if (n == null || n < 1 || n > 31) {
                          return '1–31';
                        }
                        return null;
                      },
                      onChanged: (_) => _markDirty(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _currencyCtrl.text.isEmpty
                    ? 'INR'
                    : _currencyCtrl.text,
                decoration: InputDecoration(labelText: s.currency),
                items: [
                  DropdownMenuItem(
                    value: 'INR',
                    child: Text(s.text('currencyInr')),
                  ),
                  DropdownMenuItem(
                    value: 'USD',
                    child: Text(s.text('currencyUsd')),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    _currencyCtrl.text = v;
                    _markDirty();
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<RiskProfile>(
                initialValue: _riskProfile,
                decoration: InputDecoration(labelText: s.riskProfile),
                items: RiskProfile.values
                    .map(
                      (r) => DropdownMenuItem(
                        value: r,
                        child: Text(_riskLabel(s, r)),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() {
                      _riskProfile = v;
                      _markDirty();
                    });
                  }
                },
              ),
              const SizedBox(height: 24),

              // Insights
              _InsightsSection(profile: profile),
              const SizedBox(height: 24),

              // Preferences shortcuts
              _SectionHeader(title: s.preferences),
              const SizedBox(height: 8),
              _PreferencesSection(),
              const SizedBox(height: 24),

              // Data actions
              _SectionHeader(title: s.text('dataSectionTitle')),
              const SizedBox(height: 8),
              _DataActionsSection(),
              const SizedBox(height: 32),
            ],
          ),
        ),
        floatingActionButton: _dirty
            ? FloatingActionButton.extended(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: Text(s.saveChanges),
              )
            : null,
      ),
    );
  }
}

/// Avatar hero section with photo/emoji/color pickers.
class _AvatarSection extends StatelessWidget {
  final Profile? profile;
  final String? photoPath;
  final String? avatarEmoji;
  final int? avatarColorValue;
  final VoidCallback onPickPhoto;
  final VoidCallback onRemovePhoto;
  final VoidCallback onPickEmoji;
  final VoidCallback onPickColor;

  const _AvatarSection({
    required this.profile,
    required this.photoPath,
    required this.avatarEmoji,
    required this.avatarColorValue,
    required this.onPickPhoto,
    required this.onRemovePhoto,
    required this.onPickEmoji,
    required this.onPickColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    final hasPhoto = photoPath != null && photoPath!.isNotEmpty;

    return Center(
      child: Column(
        children: [
          Stack(
            alignment: Alignment.bottomRight,
            children: [
              // ProfileAvatar owns the Hero tag so Home and Profile animate together.
              ProfileAvatar(
                profile: profile?.copyWith(
                  photoPath: Value(photoPath),
                  avatarEmoji: Value(avatarEmoji),
                  avatarColorValue: Value(avatarColorValue),
                ),
                fallbackName: profile?.name ?? s.text('youFallback'),
                size: 120,
                heroTag: 'profile-avatar',
                showRing: true,
              ),
              PopupMenuButton<String>(
                offset: const Offset(0, 40),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onSelected: (v) {
                  switch (v) {
                    case 'photo':
                      onPickPhoto();
                      break;
                    case 'emoji':
                      onPickEmoji();
                      break;
                    case 'color':
                      onPickColor();
                      break;
                    case 'remove':
                      onRemovePhoto();
                      break;
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'photo',
                    child: ListTile(
                      leading: const Icon(Icons.photo_library),
                      title: Text(s.text('choosePhoto')),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'emoji',
                    child: ListTile(
                      leading: const Icon(Icons.emoji_emotions),
                      title: Text(s.text('chooseEmoji')),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'color',
                    child: ListTile(
                      leading: const Icon(Icons.palette),
                      title: Text(s.text('chooseColour')),
                    ),
                  ),
                  if (hasPhoto)
                    PopupMenuItem(
                      value: 'remove',
                      child: ListTile(
                        leading: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                        title: Text(
                          s.removePhoto,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.edit,
                    color: scheme.onSurfaceVariant,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            profile?.name ?? s.text('yourNamePlaceholder'),
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          if ((profile?.nickname ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '@${profile!.nickname}',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: scheme.onSurfaceVariant,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// Insights section: health score, streaks, badges.
class _InsightsSection extends ConsumerWidget {
  final Profile? profile;
  const _InsightsSection({required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    final streaks = ref.watch(streaksProvider).asData?.value;

    // Simple health score calculation
    int healthScore = 0;
    if (profile != null) {
      if (profile!.monthlyIncomeMinor > 0) {
        healthScore += 25;
      }
      if (profile!.nickname != null && profile!.nickname!.isNotEmpty) {
        healthScore += 10;
      }
      if (profile!.tagline != null && profile!.tagline!.isNotEmpty) {
        healthScore += 10;
      }
      if (profile!.photoPath != null || profile!.avatarEmoji != null) {
        healthScore += 15;
      }
      if (profile!.riskProfile != RiskProfile.conservative) {
        healthScore += 10;
      }
    }
    // Streaks contribute
    if (streaks != null) {
      healthScore += (streaks.currentLoginStreak * 2).clamp(0, 30);
    }
    healthScore = healthScore.clamp(0, 100);

    Color healthColor;
    if (healthScore >= 80) {
      healthColor = Colors.green;
    } else if (healthScore >= 50) {
      healthColor = Colors.orange;
    } else {
      healthColor = Colors.red;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(title: s.insights),
        const SizedBox(height: 12),
        Row(
          children: [
            // Health score circle
            SizedBox(
              width: 80,
              height: 80,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 80,
                    height: 80,
                    child: CircularProgressIndicator(
                      value: healthScore / 100,
                      strokeWidth: 8,
                      backgroundColor: scheme.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation(healthColor),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$healthScore',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        s.text('healthShort'),
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.text('financialHealthScore'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    healthScore >= 80
                        ? s.text('healthExcellent')
                        : healthScore >= 50
                        ? s.text('healthGood')
                        : s.text('healthSetUp'),
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (streaks != null) ...[
          Text(
            s.streaksBadges,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StreakBadge(
                icon: Icons.local_fire_department,
                label: s.format('currentStreak', {
                  'days': '${streaks.currentLoginStreak}',
                }),
                color: Colors.deepOrange,
              ),
              _StreakBadge(
                icon: Icons.check_circle,
                label: s.format('longestStreak', {
                  'days': '${streaks.longestLoginStreak}',
                }),
                color: Colors.blue,
              ),
              _StreakBadge(
                icon: Icons.emoji_events,
                label: s.format('totalActiveDays', {
                  'days': '${streaks.totalActiveDays}',
                }),
                color: Colors.amber,
              ),
              if (streaks.currentLoginStreak >= 7)
                _StreakBadge(
                  icon: Icons.star,
                  label: s.text('weekWarrior'),
                  color: Colors.purple,
                ),
              if (streaks.currentLoginStreak >= 30)
                _StreakBadge(
                  icon: Icons.diamond,
                  label: s.text('monthlyMaster'),
                  color: Colors.cyan,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StreakBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _StreakBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(100)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Preferences shortcuts section.
class _PreferencesSection extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(themeControllerProvider);
    final s = AppStrings.of(context);

    return Column(
      children: [
        _PrefsTile(
          leading: Icons.language,
          title: s.language,
          subtitle: t.languageCode == 'en'
              ? s.text('languageEnglish')
              : t.languageCode == 'hi'
              ? s.text('languageHindi')
              : s.text('languageOdia'),
          onTap: () => _showLanguageSheet(context, ref),
        ),
        _PrefsTile(
          leading: Icons.palette_outlined,
          title: s.text('themeAndAccent'),
          subtitle: t.mode == ThemeMode.system
              ? s.text('themeSystem')
              : t.mode == ThemeMode.light
              ? s.text('themeLight')
              : s.text('themeDark'),
          onTap: () => _showThemeSheet(context, ref),
        ),
        _PrefsTile(
          leading: Icons.lock_outline,
          title: s.appLock,
          subtitle: t.appLockEnabled
              ? s.text('enabledBiometricPin')
              : s.text('disabledLabel'),
          onTap: () => showAppLockManager(context),
        ),
        _PrefsTile(
          leading: Icons.privacy_tip_outlined,
          title: s.text('privacyTitle'),
          subtitle: t.privacyMode
              ? s.text('amountsHidden')
              : s.text('amountsVisible'),
          onTap: () => ref
              .read(themeControllerProvider.notifier)
              .setPrivacy(!t.privacyMode),
        ),
        _PrefsTile(
          leading: Icons.notifications_outlined,
          title: s.notifications,
          subtitle: s.text('manageRemindersAlerts'),
          onTap: () => _showNotificationsSheet(context),
        ),
        _PrefsTile(
          leading: Icons.backup_outlined,
          title: s.text('backupRestoreTitle'),
          subtitle: s.text('backupRestoreSubtitle'),
          onTap: () => showBackupSheet(context),
        ),
      ],
    );
  }

  void _showThemeSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (_, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(16),
          child: _ThemeSettingsSheet(),
        ),
      ),
    );
  }

  void _showNotificationsSheet(BuildContext context) {
    final s = AppStrings.of(context);
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.notifications_active),
              title: Text(s.text('remindersTitle')),
              subtitle: Text(s.text('remindersSubtitle')),
              onTap: () => Navigator.pop(context),
            ),
            ListTile(
              leading: const Icon(Icons.assignment_late),
              title: Text(s.text('overdueAlertsTitle')),
              subtitle: Text(s.text('overdueAlertsSubtitle')),
              onTap: () => Navigator.pop(context),
            ),
            ListTile(
              leading: const Icon(Icons.celebration),
              title: Text(s.text('milestoneCelebrationsTitle')),
              subtitle: Text(s.text('milestoneCelebrationsSubtitle')),
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  void _showLanguageSheet(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.check, color: Colors.green),
              title: Text(s.text('languageEnglish')),
              onTap: () {
                ref.read(languageControllerProvider.notifier).setLanguage('en');
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.check, color: Colors.green),
              title: Text(s.text('languageHindi')),
              onTap: () {
                ref.read(languageControllerProvider.notifier).setLanguage('hi');
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.check, color: Colors.green),
              title: Text(s.text('languageOdia')),
              onTap: () {
                ref.read(languageControllerProvider.notifier).setLanguage('or');
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Theme settings sheet shown from profile preferences.
class _ThemeSettingsSheet extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(themeControllerProvider);
    final s = AppStrings.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.theme, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<ThemeMode>(
          segments: [
            ButtonSegment(
              value: ThemeMode.system,
              label: Text(s.text('themeSystem')),
            ),
            ButtonSegment(
              value: ThemeMode.light,
              label: Text(s.text('themeLight')),
            ),
            ButtonSegment(
              value: ThemeMode.dark,
              label: Text(s.text('themeDark')),
            ),
          ],
          selected: {t.mode},
          onSelectionChanged: (selection) => ref
              .read(themeControllerProvider.notifier)
              .setMode(selection.first),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.text('amoledBlack')),
          subtitle: Text(s.text('amoledSubtitle')),
          value: t.amoled,
          onChanged: (v) =>
              ref.read(themeControllerProvider.notifier).setAmoled(v),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(s.accent, style: Theme.of(context).textTheme.titleSmall),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 12,
            children: [
              for (final (i, a) in accentOptions.indexed)
                Semantics(
                  button: true,
                  selected: t.accentIndex == i,
                  label: s.format('accentOption', {
                    'n': '${i + 1}',
                    'name': s.accentName(i),
                  }),
                  child: GestureDetector(
                    onTap: () =>
                        ref.read(themeControllerProvider.notifier).setAccent(i),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: a.color,
                        shape: BoxShape.circle,
                      ),
                      child: t.accentIndex == i
                          ? const Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 24,
                            )
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PrefsTile extends StatelessWidget {
  final IconData leading;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _PrefsTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
      leading: Icon(leading, color: scheme.primary, size: 24),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
      trailing: Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
      onTap: onTap,
    );
  }
}

/// Data actions section.
class _DataActionsSection extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    return Column(
      children: [
        _DataActionTile(
          leading: Icons.download_outlined,
          title: s.exportData,
          subtitle: s.text('exportDataSubtitle'),
          onTap: () =>
              showExportSheet(context, initialRange: ExportRangeKind.all),
        ),
        _DataActionTile(
          leading: Icons.upload_outlined,
          title: s.importData,
          subtitle: s.text('importDataSubtitle'),
          onTap: () => _showImportSheet(context),
        ),
        _DataActionTile(
          leading: Icons.lock_outline,
          title: s.backupNow,
          subtitle: s.text('backupRestoreSubtitle'),
          onTap: () => showBackupSheet(context),
        ),
        _DataActionTile(
          leading: Icons.delete_forever_outlined,
          title: s.deleteAllData,
          subtitle: s.text('deleteAllDataSubtitle'),
          destructive: true,
          onTap: () => _confirmDeleteAll(context, ref),
        ),
      ],
    );
  }

  void _showImportSheet(BuildContext context) {
    final s = AppStrings.of(context);
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.table_chart),
              title: Text(s.importCsv),
              subtitle: Text(s.text('importCsvSheetSubtitle')),
              onTap: () {
                Navigator.pop(sheetContext);
                showCsvImportSheet(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf),
              title: Text(s.importPdf),
              subtitle: Text(s.text('importPdfSheetSubtitle')),
              onTap: () {
                Navigator.pop(sheetContext);
                showPdfImportSheet(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAll(BuildContext context, WidgetRef ref) async {
    final s = AppStrings.of(context);
    final ok = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (dialogContext) => AlertDialog(
        title: Text(s.deleteAllDataConfirm),
        content: Text(s.text('deleteAllDataDetailedBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(s.deleteEverything),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(deleteAllDataServiceProvider).deleteEverything();
      ref.invalidate(remindersProvider);
      ref.invalidate(bootstrapProvider);
      ref.invalidate(accountsOnceProvider);
      ref.invalidate(themeControllerProvider);
      navigator.popUntil((route) => route.isFirst);
      showSnack(messenger, snack(s.text('allDataDeleted')));
    } catch (e) {
      showSnack(
        messenger,
        snack(
          s.format('deleteAllFailed', {'error': '$e'}),
          duration: AppMotion.maybe(context, AppMotion.slow),
        ),
      );
    }
  }
}

class _DataActionTile extends StatelessWidget {
  final IconData leading;
  final String title;
  final String subtitle;
  final bool destructive;
  final VoidCallback onTap;
  const _DataActionTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    this.destructive = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = destructive ? Colors.red : scheme.onSurface;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
      leading: Icon(leading, color: color, size: 24),
      title: Text(
        title,
        style: TextStyle(fontWeight: FontWeight.w600, color: color),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
      trailing: Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
      onTap: onTap,
    );
  }
}

/// Emoji picker bottom sheet.
class _EmojiPickerSheet extends StatelessWidget {
  final String? current;
  const _EmojiPickerSheet({required this.current});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              s.text('chooseEmojiTitle'),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: kAvatarEmojis.map((emoji) {
                final selected = emoji == current;
                return GestureDetector(
                  onTap: () => Navigator.pop(context, emoji),
                  child: Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? scheme.primaryContainer
                          : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected ? scheme.primary : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: EmojiIcon(emoji, size: 24),
                  ),
                );
              }).toList(),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.clear),
            title: Text(s.clearEmoji),
            onTap: () => Navigator.pop(context, ''),
          ),
        ],
      ),
    );
  }
}

/// Color picker bottom sheet.
class _ColorPickerSheet extends StatelessWidget {
  final int? current;
  const _ColorPickerSheet({required this.current});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              s.text('chooseColourTitle'),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: kAvatarColors.map((color) {
                final selected = color == current;
                return GestureDetector(
                  onTap: () => Navigator.pop(context, color),
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Color(color),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? scheme.onSurface : Colors.transparent,
                        width: 3,
                      ),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: Color(color).withAlpha(100),
                                blurRadius: 8,
                                spreadRadius: 2,
                              ),
                            ]
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
