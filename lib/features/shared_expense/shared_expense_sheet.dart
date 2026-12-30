import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/bill_split_repository.dart';
import 'shared_expense_providers.dart';

/// Sheet for creating or editing a shared expense split with settle-up toggles.
class SharedExpenseSheet extends ConsumerWidget {
  const SharedExpenseSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const Center(
      child: Text('Shared Expense Sheet (to be implemented)'),
    );
  }
}