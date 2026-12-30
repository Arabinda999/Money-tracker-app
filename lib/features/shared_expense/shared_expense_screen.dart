import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/repositories/bill_split_repository.dart';
import 'shared_expense_providers.dart';
import 'shared_expense_sheet.dart';

/// Screen showing shared expense splits with settle-up actions.
/// Fully offline; reuses existing BillSplit/BillSplitMember infrastructure.
class SharedExpenseScreen extends ConsumerWidget {
  const SharedExpenseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final splitsAsync = ref.watch(sharedSplitsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shared Expenses'),
      ),
      body: splitsAsync.when(
        data: (splits) {
          if (splits.isEmpty) {
            return const Center(child: Text('No shared expenses yet'));
          }
          return ListView.builder(
            itemCount: splits.length,
            itemBuilder: (context, index) {
              final split = splits[index];
              return _SharedSplitTile(split: split);
            },
          );
        },
        error: (error, stack) => Center(child: Text('Error: $error')),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showDialog(
          context: context,
          builder: (_) => const SharedExpenseSheet(),
        ),
        tooltip: 'Add new shared expense',
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _SharedSplitTile extends ConsumerWidget {
  final BillSplit split;

  const _SharedSplitTile({required this.split});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.all(8),
      child: ListTile(
        title: Text('${split.title} (₹${split.totalMinor})'),
        subtitle: Text('Payer: ${split.payerAccountId ?? '—'}'),
        trailing: const Icon(Icons.arrow_forward_ios),
        onTap: () {
          // Navigate to member details / settle-up options
          // Navigation not fully implemented; tap opens details
        },
      ),
    );
  }
}