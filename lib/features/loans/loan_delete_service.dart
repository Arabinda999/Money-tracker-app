import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';
import '../reminders/reminders_providers.dart';
import '../settings/theme_controller.dart';

/// What a delete confirmation needs to tell the user up front.
class LoanDeletePreview {
  final Loan loan;
  final bool incomplete;
  final int installmentCount;
  final int reminderCount;
  final int attachmentCount;
  final int chargeRecordCount;
  final int transactionCount;

  const LoanDeletePreview({
    required this.loan,
    required this.incomplete,
    required this.installmentCount,
    required this.reminderCount,
    required this.attachmentCount,
    required this.chargeRecordCount,
    required this.transactionCount,
  });
}

/// Coordinates a loan delete across storage seams:
///
/// * the DB cascade + tombstone happen atomically in [LoanRepository];
/// * encrypted attachment blobs are moved aside (`*.deleted`) so Undo can
///   bring them back, then physically removed on purge;
/// * reminders are re-synced so already-scheduled Android alarms are
///   cancelled immediately;
/// * purge runs when the 8-second Undo window closes or after 30 days.
class LoanDeleteService {
  final AppDatabase db;
  final LoanRepository repo;
  final Future<void> Function()? onRemindersChanged;

  LoanDeleteService({
    required this.db,
    required this.repo,
    this.onRemindersChanged,
  });

  Future<LoanDeletePreview?> preview(int loanId) async {
    final loan = await repo.loanById(loanId);
    if (loan == null) return null;
    final rows = await repo.installmentsOnce(loanId);
    final prepayments = await repo.prepaymentsOnce(loanId);
    final attachments = await (db.select(db.attachments)
          ..where((a) => a.loanId.equals(loanId)))
        .get();
    final reminders = await (db.select(db.reminders)
          ..where((r) => r.linkType.equals('loan') & r.linkId.equals(loanId)))
        .get();
    final txs = await (db.select(db.transactions)
          ..where((t) => t.loanId.equals(loanId) & t.deletedAt.isNull()))
        .get();
    return LoanDeletePreview(
      loan: loan,
      incomplete: loanIsIncomplete(loan, rows),
      installmentCount: rows.length,
      reminderCount: reminders.length,
      attachmentCount: attachments.length,
      chargeRecordCount: prepayments.length,
      transactionCount: txs.length,
    );
  }

  /// Deletes the loan. Returns null when it was already gone.
  Future<LoanDeletePayload?> delete(
    int loanId, {
    bool deleteLinkedTransactions = false,
    DateTime? now,
  }) async {
    final payload = await repo.deleteLoan(
      loanId,
      deleteLinkedTransactions: deleteLinkedTransactions,
      now: now,
    );
    if (payload == null) return null;

    for (final a in payload.attachments) {
      await _quarantine(a.filePath);
    }
    await _notifyReminders();
    return payload;
  }

  /// Restores a just-deleted loan (within the Undo window).
  Future<void> undo(LoanDeletePayload payload) async {
    // Put files back first; if the DB restore fails, move them aside again.
    final movedBack = <String>[];
    for (final a in payload.attachments) {
      if (await _restoreQuarantined(a.filePath)) movedBack.add(a.filePath);
    }
    final ok = await repo.restoreLoan(payload);
    if (!ok) {
      for (final path in movedBack) {
        await _quarantine(path);
      }
      throw StateError('This loan is no longer available to restore.');
    }
    await _notifyReminders();
  }

  /// Permanently removes one tombstone + any quarantined attachment blobs.
  Future<bool> purge(int loanId) async {
    final files = await repo.trashedFilesFor(loanId);
    final purged = await repo.purgeDeletedLoan(loanId);
    if (purged) {
      for (final path in files) {
        await _deleteIfExists(path);
        await _deleteIfExists('$path.deleted');
      }
      await repo.clearTrashManifest(loanId);
    }
    return purged;
  }

  /// Purges every tombstone older than [olderThan] (30 days by default).
  Future<int> purgeStale({
    Duration olderThan = const Duration(days: 30),
    DateTime? now,
  }) async {
    final ids = await repo.purgeDeletedLoans(olderThan: olderThan, now: now);
    for (final id in ids) {
      final files = await repo.trashedFilesFor(id);
      for (final path in files) {
        await _deleteIfExists(path);
        await _deleteIfExists('$path.deleted');
      }
      await repo.clearTrashManifest(id);
    }
    return ids.length;
  }

  Future<void> _notifyReminders() async {
    final cb = onRemindersChanged;
    if (cb == null) return;
    try {
      await cb();
    } catch (_) {
      // The DB is already consistent; AppShell's reminders stream listener
      // retries the sync on the next table tick.
    }
  }

  Future<void> _quarantine(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.rename('$path.deleted');
      }
    } catch (_) {
      // A missing file or a platform restriction must not fail the delete.
      // The trash manifest still lists the path so purge retries cleanup.
    }
  }

  Future<bool> _restoreQuarantined(String path) async {
    try {
      final trash = File('$path.deleted');
      if (await trash.exists()) {
        await trash.rename(path);
        return true;
      }
    } catch (_) {
      // Fall through: the loan still restores, minus an inaccessible blob.
    }
    return false;
  }

  Future<void> _deleteIfExists(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best-effort cleanup; never block undo/purge on a locked file.
    }
  }
}

final loanDeleteServiceProvider = Provider<LoanDeleteService>((ref) {
  return LoanDeleteService(
    db: ref.watch(dbProvider),
    repo: ref.watch(loanRepoProvider),
    onRemindersChanged: () async {
      final scheduler = ref.read(reminderSchedulerProvider);
      final rows = await ref.read(reminderRepoProvider).allOnce();
      final privacy = ref.read(themeControllerProvider).privacyMode;
      final enabled = await scheduler.areNotificationsEnabled();
      await scheduler.sync(
        rows,
        privacy: privacy,
        notificationsEnabled: enabled,
      );
    },
  );
});
