import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';
import '../../domain/models/enums.dart';
import 'attachment_store.dart';
import 'doc_models.dart';

/// A scan-to-create failure that is safe to show to the user verbatim.
class LoanScanException implements Exception {
  final String message;
  const LoanScanException(this.message);
  @override
  String toString() => message;
}

final createLoanFromScanUseCaseProvider =
    Provider<CreateLoanFromScanUseCase>((ref) {
  return CreateLoanFromScanUseCase(
    db: ref.watch(dbProvider),
    repo: ref.watch(loanRepoProvider),
    attachmentStore: ref.watch(attachmentStoreProvider),
  );
});

/// Turns a confirmed [LoanDraft] (from the document scanner) into a real loan.
///
/// Everything — duplicate check, loan, amortization schedule and the optional
/// scanned-document attachment — happens inside one database transaction, so a
/// failure never leaves a half-created loan behind. [undo] reverses creation
/// completely (it is a hard delete because the caller only offers Undo right
/// after creation, before any EMI is marked paid).
class CreateLoanFromScanUseCase {
  final AppDatabase db;
  final LoanRepository repo;
  final AttachmentStore attachmentStore;

  CreateLoanFromScanUseCase({
    required this.db,
    required this.repo,
    required this.attachmentStore,
  });

  Future<int> execute(
    LoanDraft draft, {
    StoredAttachment? attachment,
  }) async {
    _validate(draft);

    final lender = draft.lender!.trim();
    final principal = draft.principalMinor!;
    final tenure = draft.tenureMonths!;
    final annualRatePct = draft.annualRatePct!;
    final rateKind = draft.rateKind ?? RateKind.reducing;
    final startDate = draft.startDate ?? DateTime.now();
    final dueDay = (draft.dueDay ?? 5).clamp(1, 31);
    final type = draft.type ?? LoanType.personal;

    return db.transaction(() async {
      // Re-scanning the same sanction letter must not create a second loan.
      final duplicate = await (db.select(db.loans)
            ..where((l) =>
                l.deletedAt.isNull() &
                l.name.equals(lender) &
                l.principalMinor.equals(principal) &
                l.tenureMonths.equals(tenure)))
          .getSingleOrNull();
      if (duplicate != null) {
        throw LoanScanException(
          'A $lender loan for this amount and tenure already exists.',
        );
      }

      final loanId = await repo.createLoan(
        name: lender,
        type: type,
        principalMinor: principal,
        annualRatePct: annualRatePct,
        rateKind: rateKind,
        tenureMonths: tenure,
        startDate: startDate,
        dueDay: dueDay,
        notes: _notesFor(draft),
        upfrontChargesMinor: draft.processingFeeMinor ?? 0,
        upfrontGstMinor: draft.gstMinor ?? 0,
        foreclosureChargesPct: draft.foreclosurePct ?? 0,
        minPrepayMinor: draft.minPrepayMinor ?? 0,
      );

      if (draft.firstEmiDate != null) {
        await _alignScheduleToFirstEmi(loanId, draft.firstEmiDate!);
      }

      if (attachment != null) {
        await db.into(db.attachments).insert(
              AttachmentsCompanion.insert(
                loanId: Value(loanId),
                filePath: attachment.path,
                kind: const Value(3),
                label: const Value('Scanned loan document'),
                mimeType: Value(attachment.mimeType),
                byteSize: Value(attachment.byteSize),
                createdAt: DateTime.now().millisecondsSinceEpoch,
              ),
            );
      }

      return loanId;
    });
  }

  /// Hard-deletes a loan created by [execute] (the Undo action).
  ///
  /// Returns `true` when a loan was removed. Encrypted attachment blobs are
  /// deleted after the transaction commits; a missing file is ignored.
  Future<bool> undo(int loanId) async {
    final files = <String>[];
    final removed = await db.transaction(() async {
      final loan = await (db.select(db.loans)
            ..where((l) => l.id.equals(loanId)))
          .getSingleOrNull();
      if (loan == null) return false;

      final attachments = await (db.select(db.attachments)
            ..where((a) => a.loanId.equals(loanId)))
          .get();
      files.addAll(attachments.map((a) => a.filePath));

      await (db.update(db.transactions)
            ..where((t) => t.loanId.equals(loanId)))
          .write(const TransactionsCompanion(loanId: Value(null)));
      await (db.delete(db.loanInstallments)
            ..where((i) => i.loanId.equals(loanId)))
          .go();
      await (db.delete(db.loanPrepayments)
            ..where((p) => p.loanId.equals(loanId)))
          .go();
      await (db.delete(db.attachments)
            ..where((a) => a.loanId.equals(loanId)))
          .go();
      await (db.delete(db.reminders)
            ..where((r) => r.linkType.equals('loan') & r.linkId.equals(loanId)))
          .go();
      await (db.delete(db.loans)..where((l) => l.id.equals(loanId))).go();
      return true;
    });

    if (removed) {
      for (final path in files) {
        try {
          await attachmentStore.delete(path);
        } catch (_) {
          // A missing blob must not make Undo look like it failed.
        }
      }
    }
    return removed;
  }

  static void _validate(LoanDraft draft) {
    if ((draft.lender ?? '').trim().isEmpty) {
      throw const LoanScanException('Lender name is required.');
    }
    if ((draft.principalMinor ?? 0) <= 0) {
      throw const LoanScanException('Loan amount is required.');
    }
    if (draft.annualRatePct == null || draft.annualRatePct! < 0) {
      throw const LoanScanException('Interest rate is required.');
    }
    final tenure = draft.tenureMonths ?? 0;
    if (tenure <= 0 || tenure > 360) {
      throw const LoanScanException('Tenure must be 1–360 months.');
    }
  }

  static String? _notesFor(LoanDraft draft) {
    final parts = <String>[
      if ((draft.borrowerName ?? '').trim().isNotEmpty)
        'Borrower: ${draft.borrowerName!.trim()}',
      if ((draft.accountLast4 ?? '').trim().isNotEmpty)
        'Loan account ending ${draft.accountLast4!.trim()}',
      if ((draft.notes ?? '').trim().isNotEmpty) draft.notes!.trim(),
    ];
    return parts.isEmpty ? null : parts.join('\n');
  }

  /// The scanner reads both the disbursal date and the printed "First EMI
  /// date". [LoanRepository.createLoan] always schedules from startDate, so
  /// when the document states the first EMI explicitly we move the whole
  /// schedule to start on that exact date (day clamped for short months).
  Future<void> _alignScheduleToFirstEmi(
    int loanId,
    DateTime firstEmiDate,
  ) async {
    final rows = await (db.select(db.loanInstallments)
          ..where((i) => i.loanId.equals(loanId))
          ..orderBy([(i) => OrderingTerm.asc(i.seq)]))
        .get();
    for (var i = 0; i < rows.length; i++) {
      final month = DateTime(firstEmiDate.year, firstEmiDate.month + i, 1);
      final day = firstEmiDate.day.clamp(
        1,
        AppDate.daysInMonth(month.year, month.month),
      );
      final dueKey = AppDate.dateKey(
        DateTime(month.year, month.month, day),
      );
      if (rows[i].dueDate != dueKey) {
        await (db.update(db.loanInstallments)
              ..where((x) => x.id.equals(rows[i].id)))
            .write(LoanInstallmentsCompanion(dueDate: Value(dueKey)));
      }
    }
  }
}
