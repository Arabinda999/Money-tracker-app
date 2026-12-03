import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/repositories/recurring_detection_service.dart';
import '../../domain/services/subscription_auditor.dart';
import '../recurring_detection/recurring_detection_providers.dart';

/// Provider for the SubscriptionAuditor service.
final subscriptionAuditorProvider = Provider<SubscriptionAuditor>((ref) {
  return SubscriptionAuditor();
});

/// Provider for the subscription audit result, refreshed when patterns change.
final subscriptionAuditProvider = FutureProvider<SubscriptionAudit>((ref) async {
  final patterns = await ref.watch(recurringPatternsProvider.future);
  final auditor = ref.watch(subscriptionAuditorProvider);
  return auditor.audit(patterns);
});