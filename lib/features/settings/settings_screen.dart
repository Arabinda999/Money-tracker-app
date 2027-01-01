import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_info.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/platform/app_links.dart';
import '../../core/platform/build_identity.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/providers.dart';
import '../backup/backup_sheet.dart';
import '../dashboard/dashboard_providers.dart';
import '../data/delete_all_data_service.dart';
import '../doc_import/doc_privacy_sheet.dart';
import '../home/home_providers.dart';
import '../home_widget/home_widget_providers.dart';
import '../home_widget/home_widget_service.dart';
import '../import/csv_import_sheet.dart';
import '../import/pdf_import_sheet.dart';
import 'manage_entities_screen.dart';
import '../sync/sync_screen.dart';
import '../bill_split/bill_split_screen.dart';
import '../net_worth/net_worth_screen.dart';
import '../recurring_detection/recurring_detection_screen.dart';
import '../subscription_audit/subscription_audit_screen.dart';
import '../tax_saver/tax_saver_screen.dart';
import '../tips/tip_card.dart';
import '../upi_mandates/upi_mandate_tracker_screen.dart';
import '../onboarding/bootstrap_provider.dart';
import '../reminders/reminders_providers.dart';
import '../reports/export_service.dart';
import '../reports/export_sheet.dart';
import '../security/security_settings.dart';
import '../sms_capture/sms_capture_providers.dart';
import '../sms_capture/sms_capture_screen.dart';
import '../gst_scanner/gst_scan_screen.dart';
import 'theme_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(themeControllerProvider);
    final profile = ref.watch(profileProvider).value;
    final demoActive = ref.watch(demoActiveProvider).value ?? false;
    final smsDraftCount = ref.watch(smsAutoScanProvider).asData?.value ?? 0;
    // Play has no SMS permission: show an importer, not scan controls.
    final importOnly =
        ref.watch(smsInboxCapabilityProvider).asData?.value == false;
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(s.text('settingsTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Profile
          _ProfileCard(
            profileName: profile?.name,
            incomeMinor: profile?.monthlyIncomeMinor,
            incomeDay: profile?.incomeDay,
          ),
          const SizedBox(height: 16),

          // Appearance
          _SectionTitle(s.text('setAppearanceTitle')),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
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
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.text('amoledBlack')),
                    subtitle: Text(s.text('amoledSubtitle')),
                    value: t.amoled,
                    onChanged: (v) =>
                        ref.read(themeControllerProvider.notifier).setAmoled(v),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      s.text('accent'),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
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
                              onTap: () => ref
                                  .read(themeControllerProvider.notifier)
                                  .setAccent(i),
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
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Privacy & Security
          _SectionTitle(s.text('privacySecuritySection')),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(s.text('privacyMode')),
                  subtitle: Text(s.text('privacyModeSubtitle')),
                  secondary: Icon(
                    Icons.visibility_off_outlined,
                    color: scheme.primary,
                  ),
                  value: t.privacyMode,
                  onChanged: (v) =>
                      ref.read(themeControllerProvider.notifier).setPrivacy(v),
                ),
                const AppLockListTile(),
                const BlockScreenshotsTile(),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.policy_outlined, color: scheme.primary),
                  title: Text(s.text('privacyPolicyTitle')),
                  subtitle: Text(s.text('privacyPolicySubtitle')),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => _openPrivacyPolicy(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Data
          _SectionTitle(s.text('dataSectionTitle')),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(
                    Icons.science_outlined,
                    color: demoActive
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                  title: Text(s.text('demoDataTitle')),
                  subtitle: Text(s.text('demoDataSubtitle')),
                  value: demoActive,
                  onChanged: (v) => _toggleDemo(context, ref, v),
                ),
                ListTile(
                  leading: Icon(Icons.ios_share, color: scheme.primary),
                  title: Text(s.text('exportCsvPdfTitle')),
                  subtitle: Text(s.text('exportCsvPdfSubtitle')),
                  onTap: () => showExportSheet(
                    context,
                    initialRange: ExportRangeKind.all,
                  ),
                ),
                ListTile(
                  leading: Icon(
                    Icons.document_scanner_outlined,
                    color: scheme.primary,
                  ),
                  title: Text(s.text('documentImportTitle')),
                  subtitle: Text(s.text('documentImportSubtitle')),
                  onTap: () => showDocumentImportSheet(context, ref),
                ),
                ListTile(
                  leading: Icon(Icons.sync_outlined, color: scheme.primary),
                  title: Text(s.text('backupSyncTitle')),
                  subtitle: Text(s.text('backupSyncSubtitle')),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const SyncScreen()),
                  ),
                ),
                ListTile(
                  leading: Icon(
                    Icons.cloud_upload_outlined,
                    color: scheme.primary,
                  ),
                  title: Text(s.text('encryptedBackupTitle')),
                  subtitle: Text(s.text('encryptedBackupSubtitle')),
                  onTap: () => showBackupSheet(context),
                ),
                ListTile(
                  leading: Icon(
                    Icons.file_download_outlined,
                    color: scheme.primary,
                  ),
                  title: Text(s.text('importCsv')),
                  subtitle: Text(s.text('importCsvSubtitle')),
                  onTap: () => showCsvImportSheet(context),
                ),
                ListTile(
                  leading: Icon(
                    Icons.picture_as_pdf_outlined,
                    color: scheme.primary,
                  ),
                  title: Text(s.text('importPdf')),
                  subtitle: Text(s.text('importPdfSubtitle')),
                  onTap: () => showPdfImportSheet(context),
                ),
                ListTile(
                  leading: Icon(Icons.delete_forever, color: AppColors.danger),
                  title: Text(
                    s.text('deleteAll'),
                    style: TextStyle(color: AppColors.danger),
                  ),
                  subtitle: Text(s.text('deleteAllSubtitle')),
                  onTap: () => _confirmWipe(context, ref),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Notifications
          _SectionTitle(s.text('notificationsTitle')),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    importOnly
                        ? Icons.content_paste_go_rounded
                        : Icons.sms_outlined,
                    color: scheme.primary,
                  ),
                  title: Text(
                    importOnly
                        ? s.text('smsImportTitle')
                        : s.text('smsCaptureTitle'),
                  ),
                  subtitle: Text(
                    importOnly
                        ? s.text('smsImportSubtitle')
                        : s.text('smsCaptureSubtitle'),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (smsDraftCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Badge.count(count: smsDraftCount),
                        ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SmsCaptureScreen(),
                    ),
                  ),
                ),
                if (!importOnly) ...[
                  SwitchListTile(
                    secondary: Icon(
                      Icons.smartphone_outlined,
                      color: scheme.primary,
                    ),
                    title: Text(s.text('autoScanOnOpenTitle')),
                    subtitle: Text(s.text('autoScanOnOpenSubtitle')),
                    value: t.smsAutoScan,
                    onChanged: (v) => ref
                        .read(themeControllerProvider.notifier)
                        .setSmsAutoScan(v),
                  ),
                  SwitchListTile(
                    secondary: Icon(
                      Icons.auto_mode_outlined,
                      color: scheme.primary,
                    ),
                    title: Text(s.text('backgroundSmsCaptureTitle')),
                    subtitle: Text(s.text('backgroundSmsCaptureSubtitle')),
                    value: t.smsBackgroundCapture,
                    onChanged: (v) async {
                      if (v) {
                        final reader = ref.read(smsReaderProvider);
                        final granted = await reader.requestReceivePermission();
                        if (!granted) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  s.text('backgroundSmsPermissionRequired'),
                                ),
                              ),
                            );
                          }
                          return;
                        }
                      }
                      ref
                          .read(themeControllerProvider.notifier)
                          .setSmsBackgroundCapture(v);
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Tools
          _SectionTitle(s.text('toolsTitle')),
          Card(
            child: Column(
              children: [
                ListTile(
                  key: const Key('settings-manage-entities'),
                  leading: Icon(
                    Icons.category_outlined,
                    color: scheme.primary,
                  ),
                  title: Text(s.manageEntitiesTitle),
                  subtitle: Text(s.manageEntitiesSubtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ManageEntitiesScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: Icon(
                    Icons.trending_up_rounded,
                    color: scheme.primary,
                  ),
                  title: Text(s.text('netWorthTrackerTitle')),
                  subtitle: Text(s.text('netWorthTrackerSubtitle')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NetWorthScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.group_outlined, color: scheme.primary),
                  title: Text(s.text('splitBillsTitle')),
                  subtitle: Text(s.text('splitBillsSubtitle')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BillSplitScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.savings_outlined, color: scheme.primary),
                  title: Text(s.text('taxSaverTitle')),
                  subtitle: Text(s.text('taxSaverSubtitle')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TaxSaverScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: Icon(
                    Icons.subscriptions_outlined,
                    color: scheme.primary,
                  ),
                  title: Text(s.text('subscriptionAuditTitle')),
                  subtitle: Text(s.text('subscriptionAuditSettingsSubtitle')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SubscriptionAuditScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.repeat_outlined, color: scheme.primary),
                  title: Text(s.text('recurringBillDetectionTitle')),
                  subtitle: Text(s.text('recurringBillDetectionSubtitle')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const RecurringDetectionScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.autorenew_rounded, color: scheme.primary),
                  title: Text(AppStrings.of(context).upiMandatesTitle),
                  subtitle: Text(
                    AppStrings.of(context).upiMandatesSettingsSubtitle,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const UpiMandateTrackerScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: Icon(
                    Icons.receipt_long_outlined,
                    color: scheme.primary,
                  ),
                  title: Text(s.text('gstScannerTitle')),
                  subtitle: Text(s.text('gstScannerSubtitle')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showGstScanScreen(context),
                ),
                ListTile(
                  leading: Icon(Icons.widgets_outlined, color: scheme.primary),
                  title: Text(s.text('homeWidgetTitle')),
                  subtitle: Text(s.text('homeWidgetSubtitle')),
                  trailing: const Icon(Icons.add_to_home_screen_outlined),
                  onTap: () => _pinWidget(context, ref),
                ),
                ListTile(
                  leading: Icon(
                    Icons.lightbulb_outline_rounded,
                    color: scheme.primary,
                  ),
                  title: Text(s.tipsSettingsTitle),
                  subtitle: Text(s.tipsSettingsSubtitle),
                  trailing: const Icon(Icons.tune_rounded),
                  onTap: () => showTipSettingsSheet(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // About
          const _AboutCard(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _toggleDemo(BuildContext context, WidgetRef ref, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    final s = AppStrings.of(context);
    final svc = ref.read(demoServiceProvider);
    if (on) {
      await svc.load();
      showSnack(messenger, snack(s.text('demoLoadedToast')));
    } else {
      await svc.remove();
      showSnack(messenger, snack(s.text('demoRemovedToast')));
    }
    // Accounts appear/disappear with the demo set — refresh editor snapshots.
    ref.invalidate(accountsOnceProvider);
  }

  Future<void> _confirmWipe(BuildContext context, WidgetRef ref) async {
    final s = AppStrings.of(context);
    final ok = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteEverythingTitle),
        content: Text(s.deleteEverythingBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.deleteEverything),
          ),
        ],
      ),
    );
    if (ok == true) {
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      try {
        await ref.read(deleteAllDataServiceProvider).deleteEverything();
        ref.invalidate(remindersProvider);
        ref.invalidate(themeControllerProvider);
        ref.invalidate(bootstrapProvider);
        ref.invalidate(accountsOnceProvider);
        if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        showSnack(messenger, snack(s.text('allDataDeleted')));
      } catch (e) {
        showSnack(
          messenger,
          snack(
            s.format('deleteAllFailed', {'error': '$e'}),
            duration: const Duration(seconds: 6),
          ),
        );
      }
    }
  }

  /// Seeds the widget with the latest month snapshot, then asks the launcher
  /// to pin it. Launchers without pin support get a hint instead of a failure.
  Future<void> _openPrivacyPolicy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final s = AppStrings.of(context);
    final opened = await AppLinks.openExternal(privacyPolicyUrl);
    if (!opened) {
      showSnack(
        messenger,
        snack(s.format('couldNotOpenBrowser', {'url': privacyPolicyUrl})),
      );
    }
  }

  Future<void> _pinWidget(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final s = AppStrings.of(context);
    final service = ref.read(homeWidgetServiceProvider);

    final summary = ref.read(homeSummaryProvider).asData?.value;
    if (summary != null) {
      await service.publish(
        MoneyWidgetData.fromSummary(
          summary,
          privacy: ref.read(themeControllerProvider).privacyMode,
        ),
      );
    }

    final pinned = await service.requestPin();
    showSnack(
      messenger,
      snack(pinned ? s.text('widgetPinConfirm') : s.text('widgetPinPicker')),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _ProfileCard extends ConsumerWidget {
  final String? profileName;
  final int? incomeMinor;
  final int? incomeDay;
  const _ProfileCard({
    required this.profileName,
    required this.incomeMinor,
    required this.incomeDay,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    final name = profileName ?? '—';
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _editProfile(context, ref),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  name.isEmpty ? 'A' : name[0].toUpperCase(),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.format('profileIncome', {
                        'amount': Money.inr(incomeMinor ?? 0),
                        'day': '${incomeDay ?? 1}',
                      }),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.edit_outlined, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editProfile(BuildContext context, WidgetRef ref) async {
    final s = AppStrings.of(context);
    final repo = ref.read(profileRepoProvider);
    final p = await repo.current();
    if (p == null || !context.mounted) return;
    final nameCtrl = TextEditingController(text: p.name);
    final incomeCtrl = TextEditingController(
      text: p.monthlyIncomeMinor == 0
          ? ''
          : Money.inr(p.monthlyIncomeMinor, withSymbol: false),
    );
    int day = p.incomeDay;
    final ok = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(s.editProfile),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(labelText: s.name),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: incomeCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.monthlyIncome,
                  prefixText: '₹ ',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(s.monthStarts),
                  Expanded(
                    child: Slider(
                      value: day.toDouble(),
                      min: 1,
                      max: 31,
                      divisions: 30,
                      label: '$day',
                      onChanged: (v) => setState(() => day = v.round()),
                    ),
                  ),
                  SizedBox(width: 28, child: Center(child: Text('$day'))),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await repo.update(
        id: p.id,
        name: nameCtrl.text.trim().isEmpty ? null : nameCtrl.text.trim(),
        monthlyIncomeMinor: incomeCtrl.text.trim().isEmpty
            ? 0
            : Money.parse(incomeCtrl.text),
        incomeDay: day,
      );
      ref.invalidate(homeSummaryProvider);
    }
  }
}

/// Settings > About: shows the installed build identity (flavor, version,
/// build number, package name and signing-certificate prefix) read from
/// Android's PackageManager, with a Copy button for troubleshooting.
class _AboutCard extends StatefulWidget {
  const _AboutCard();

  @override
  State<_AboutCard> createState() => _AboutCardState();
}

class _AboutCardState extends State<_AboutCard> {
  late final Future<BuildIdentity> _identity = BuildIdentity.load();

  Future<void> _copy(BuildContext context, BuildIdentity id) async {
    await Clipboard.setData(ClipboardData(text: id.copyText));
    if (!context.mounted) return;
    showSnack(
      ScaffoldMessenger.of(context),
      snack(AppStrings.of(context).text('buildInfoCopied')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<BuildIdentity>(
          future: _identity,
          builder: (context, snap) {
            final id = snap.data;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$appDisplayName $appVersion',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  s.text('aboutOfflineBlurb'),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                if (id == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else ...[
                  const Divider(height: 24),
                  _AboutRow(label: s.text('aboutAppLabel'), value: id.appName),
                  _AboutRow(
                    label: s.text('aboutFlavorLabel'),
                    value: id.flavorLabel,
                  ),
                  _AboutRow(
                    label: s.text('aboutVersionLabel'),
                    value: id.versionLine,
                  ),
                  _AboutRow(
                    label: s.text('aboutPackageLabel'),
                    value: id.packageName,
                  ),
                  _AboutRow(
                    label: s.text('aboutSigningCertLabel'),
                    value: id.certLine,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: () => _copy(context, id),
                        icon: const Icon(Icons.copy, size: 18),
                        label: Text(s.text('copyBuildInfo')),
                      ),
                      if (id.flavor == 'sideload')
                        TextButton.icon(
                          onPressed: () async {
                            final opened = await AppLinks.openExternal(
                              latestReleaseUrl,
                            );
                            if (!opened && context.mounted) {
                              showSnack(
                                ScaffoldMessenger.of(context),
                                snack(
                                  s.format('couldNotOpenBrowser', {
                                    'url': latestReleaseUrl,
                                  }),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.system_update_alt, size: 18),
                          label: Text(s.text('checkForUpdates')),
                        ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }
}
