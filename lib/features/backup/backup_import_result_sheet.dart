import 'package:flutter/material.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';

class BackupImportResultSheet extends StatelessWidget {
  final int transactions;
  final int accounts;
  final int categories;
  final int attachments;
  final DateTime backupCreatedAt;
  final VoidCallback onDone;

  const BackupImportResultSheet({
    super.key,
    required this.transactions,
    required this.accounts,
    required this.categories,
    required this.attachments,
    required this.backupCreatedAt,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    final date = AppDate.fmtFullDate(backupCreatedAt);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: scheme.successContainer,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.check_rounded,
              size: 45,
              color: scheme.success,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            s.backupImportSuccess,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: scheme.success,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            s.backupImportSuccessDetail(date),
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                Text(
                  s.backupImportStats,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _StatItem(
                      icon: Icons.receipt_outlined,
                      label: s.transactions,
                      value: transactions,
                    ),
                    _StatItem(
                      icon: Icons.account_balance_wallet_outlined,
                      label: s.accounts,
                      value: accounts,
                    ),
                    _StatItem(
                      icon: Icons.category_outlined,
                      label: s.categories,
                      value: categories,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _StatItem(
                      icon: Icons.attach_file_outlined,
                      label: s.attachments,
                      value: attachments,
                    ),
                    _StatItem(
                      icon: Icons.folder_outlined,
                      label: s.backup,
                      value: '1',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: onDone,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text(s.done),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final dynamic value;

  const _StatItem({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Icon(icon, size: 20, color: scheme.onSurfaceVariant),
        const SizedBox(height: 4),
        Text(
          value.toString(),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}
