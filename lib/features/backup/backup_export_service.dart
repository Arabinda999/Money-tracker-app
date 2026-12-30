// Backup export service that creates encrypted backup files for the export sheet
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/repositories/account_repository.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/attachment_repository.dart';
import '../doc_import/attachment_store.dart';
import 'backup_service.dart';

class BackupExportService {
  final AppDatabase db;
  final TransactionRepository transactionRepo;
  final AccountRepository accountRepo;
  final CategoryRepository categoryRepo;
  final AttachmentRepository attachmentRepo;
  final AttachmentStore? attachments;
  final BackupService backupService;

  BackupExportService(
    this.db, 
    this.transactionRepo,
    this.accountRepo,
    this.categoryRepo,
    this.attachmentRepo,
    this.attachments,
    this.backupService,
  );

  Future<String> createBackupFile() async {
    // 1. Snapshot all data
    final transactions = await transactionRepo.getAll();
    final accounts = await accountRepo.getAll();
    final categories = await categoryRepo.getAll();
    final attachments = attachments != null 
        ? await attachments!.getAllAttachments()
        : await attachmentRepo.getAll();

    // 2. Create BackupArchive
    final archive = BackupArchive(
      version: kBackupFormatVersion,
      createdAt: DateTime.now().toUtc(),
      schemaVersion: db.schemaVersion,
      transactions: [
        for (final tx in transactions) 
          BackupTransaction(
            id: tx.id,
            kind: tx.kind,
            amountMinor: tx.amountMinor,
            categoryId: tx.categoryId,
            accountId: tx.accountId,
            loanId: tx.loanId,
            cardId: tx.cardId,
            dateKey: tx.dateKey,
            occurredAt: tx.occurredAt,
            note: tx.note,
            currency: tx.currency,
            source: tx.source,
            createdAt: tx.createdAt,
            updatedAt: tx.updatedAt,
          ),
      ],
      accounts: [
        for (final a in accounts)
          BackupAccount(
            id: a.id,
            name: a.name,
            type: a.type,
            parentId: a.parentId,
            isArchived: a.isArchived,
            createdAt: a.createdAt,
            updatedAt: a.updatedAt,
          ),
      ],
      categories: [
        for (final c in categories)
          BackupCategory(
            id: c.id,
            name: c.name,
            parentId: c.parentId,
            color: c.color,
            icon: c.icon,
            isIncome: c.isIncome,
            isExpense: c.isExpense,
            createdAt: c.createdAt,
            updatedAt: c.updatedAt,
          ),
      ],
      attachments: [
        for (final a in attachments)
          BackupAttachment(
            id: a.id,
            path: a.path,
            mimeType: a.mimeType,
            originalFileName: a.originalFileName,
            createdAt: a.createdAt,
            updatedAt: a.updatedAt,
          ),
      ],
    );

    // 3. Encrypt the archive
    final passphrase = await _getPassphrase();
    final encrypted = await backupService.encrypt(
      archive.toJson(),
      passphrase: passphrase,
      iterations: kBackupIterations,
    );

    // 4. Write to temp file
    final tempDir = Directory.systemTemp.createTempSync('arabinda_backup');
    final file = File('${tempDir.path}/backup_${DateTime.now().millisecondsSinceEpoch}.abbackup');
    await file.writeAsBytes(encrypted, flush: true);

    return file.path;
  }

  Future<String> _getPassphrase() async {
    // Get or prompt for passphrase
    final stored = await ref.read(passphraseProvider).future;
    if (stored != null) return stored;
    
    // Show dialog to get passphrase
    final context = ref.read(navigatorKeyProvider).currentContext!;
    final result = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Backup password'),
        content: const Text('Enter a password to encrypt your backup'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () {
            final controller = TextEditingController();
            showDialog(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('Set backup password'),
                content: TextField(
                  controller: controller,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password (min 8 chars)',
                  ),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                  TextButton(onPressed: () {
                    if (controller.text.length < 8) {
                      showSnack(ScaffoldMessenger.of(context), snack('Password too short (min 8 chars)'));
                      return;
                    }
                    ref.read(passphraseProvider.notifier).update(controller.text);
                    Navigator.pop(context, controller.text);
                  }, child: const Text('OK')),
                ],
              ),
            );
          }, child: const Text('Set password')),
        ],
      ),
    );
    if (result == null) throw const BackupException('Backup cancelled');
    return result;
  }
}
