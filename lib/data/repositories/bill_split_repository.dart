import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:path_provider/path_provider.dart';

import '../db/app_database.dart';

/// Repository for bill splits and split members.
class BillSplitRepository {
  final AppDatabase db;
  BillSplitRepository(this.db);

  /// Watch all bill splits, newest first.
  Stream<List<BillSplit>> watchAll() {
    return (db.select(db.billSplits)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// Get all bill splits, newest first.
  Future<List<BillSplit>> getAll() {
    return (db.select(db.billSplits)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  /// Get a single bill split by ID.
  Future<BillSplit?> byId(int id) {
    return (db.select(db.billSplits)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// Watch a single bill split by ID.
  Stream<BillSplit?> watchById(int id) {
    return (db.select(db.billSplits)..where((t) => t.id.equals(id)))
        .watchSingleOrNull();
  }

  /// Watch members for a given split.
  Stream<List<BillSplitMember>> watchMembers(int splitId) {
    return (db.select(db.billSplitMembers)
          ..where((t) => t.splitId.equals(splitId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  /// Watch shared splits (all splits, newest first).
  Stream<List<BillSplit>> watchSharedSplits() {
    return (db.select(db.billSplits)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// Net balance for a split (sum of all members' netOwedMinor).
  Stream<int> watchSharedBalance(int splitId) {
    return (db.select(db.billSplitMembers)
          ..where((t) => t.splitId.equals(splitId)))
        .watch()
        .map((members) => members.fold<int>(0, (sum, m) => sum + m.netOwedMinor));
  }

  /// Create a split with its members (convenience for importShared flow).
  Future<int> addSplitWithMembers(
    BillSplitsCompanion splitCompanion,
    List<BillSplitMember> members,
  ) async {
    return await db.transaction(() async {
      final splitId = await db.into(db.billSplits).insert(splitCompanion);
      for (final member in members) {
        final memberCompanion = BillSplitMembersCompanion.insert(
          splitId: splitId,
          name: member.name,
          shareMinor: member.shareMinor,
          netOwedMinor: Value(member.netOwedMinor),
          isSettled: Value(member.isSettled),
          isPaid: Value(member.isPaid),
          paidOn: Value(member.paidOn),
        );
        await db.into(db.billSplitMembers).insert(memberCompanion);
      }
      return splitId;
    });
  }

  /// Create a split only (without members).
  Future<int> addSplitOnly(BillSplitsCompanion splitCompanion) async {
    return await db.into(db.billSplits).insert(splitCompanion);
  }

  /// Get members for a given split.
  Future<List<BillSplitMember>> getMembers(int splitId) {
    return (db.select(db.billSplitMembers)
          ..where((t) => t.splitId.equals(splitId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  /// Create a new bill split with members in a transaction.
  /// Returns the new split ID.
  Future<int> create({
    required String title,
    required String dateKey,
    required int totalMinor,
    required int? payerAccountId,
    required String? note,
    required List<BillSplitMembersCompanion> members,
  }) async {
    return await db.transaction(() async {
      final splitId = await db.into(db.billSplits).insert(
            BillSplitsCompanion.insert(
              title: title,
              dateKey: dateKey,
              totalMinor: totalMinor,
              payerAccountId: payerAccountId == null
                  ? const Value.absent()
                  : Value(payerAccountId),
              note: note == null ? const Value.absent() : Value(note),
              createdAt: DateTime.now().millisecondsSinceEpoch,
            ),
          );
      for (final m in members) {
        await db.into(db.billSplitMembers).insert(
              BillSplitMembersCompanion.insert(
                splitId: splitId,
                name: m.name.value,
                shareMinor: m.shareMinor.value,
                isPaid: Value(m.isPaid.value),
                paidOn: m.paidOn.present ? m.paidOn : const Value.absent(),
              ),
            );
      }
      return splitId;
    });
  }

  /// Update a bill split and its members.
  Future<void> update({
    required int splitId,
    required String title,
    required String dateKey,
    required int totalMinor,
    required int? payerAccountId,
    required String? note,
    required List<BillSplitMemberUpdate> members,
  }) async {
    await db.transaction(() async {
      // Update the split
      await (db.update(db.billSplits)..where((t) => t.id.equals(splitId)))
          .write(BillSplitsCompanion(
        title: Value(title),
        dateKey: Value(dateKey),
        totalMinor: Value(totalMinor),
        payerAccountId: payerAccountId == null
            ? const Value.absent()
            : Value(payerAccountId),
        note: note == null ? const Value.absent() : Value(note),
      ));

      // Get existing member IDs
      final existingMembers = await getMembers(splitId);
      final existingIds = existingMembers.map((m) => m.id).toSet();
      final updatedIds = <int>{};

      for (final m in members) {
        if (m.id != null) {
          // Update existing
          updatedIds.add(m.id!);
          await (db.update(db.billSplitMembers)
                ..where((t) => t.id.equals(m.id!)))
              .write(BillSplitMembersCompanion(
            name: Value(m.name),
            shareMinor: Value(m.shareMinor),
            isPaid: Value(m.isPaid),
            paidOn: m.paidOn == null
                ? const Value.absent()
                : Value(m.paidOn!),
          ));
        } else {
          // Insert new
          await db.into(db.billSplitMembers).insert(
                BillSplitMembersCompanion.insert(
                  splitId: splitId,
                  name: m.name,
                  shareMinor: m.shareMinor,
                  isPaid: Value(m.isPaid),
                  paidOn: m.paidOn == null
                      ? const Value.absent()
                      : Value(m.paidOn!),
                ),
              );
        }
      }

      // Delete removed members
      final toDelete = existingIds.difference(updatedIds);
      for (final id in toDelete) {
        await (db.delete(db.billSplitMembers)..where((t) => t.id.equals(id)))
            .go();
      }
    });
  }

  /// Update a single member's paid status and paidOn date.
  Future<void> updateMemberPaid({
    required int memberId,
    required bool isPaid,
    String? paidOn,
  }) async {
    await (db.update(db.billSplitMembers)..where((t) => t.id.equals(memberId)))
        .write(BillSplitMembersCompanion(
      isPaid: Value(isPaid),
      paidOn: paidOn == null ? const Value.absent() : Value(paidOn),
    ));
  }

  /// Delete a bill split and its members.
  Future<void> delete(int splitId) {
    return db.transaction(() async {
      await (db.delete(db.billSplitMembers)
            ..where((t) => t.splitId.equals(splitId)))
          .go();
      await (db.delete(db.billSplits)..where((t) => t.id.equals(splitId)))
          .go();
    });
  }

  /// Restore a bill split and its members (for undo).
  Future<void> restore(BillSplit split, List<BillSplitMember> members) {
    return db.transaction(() async {
      await db.into(db.billSplits).insert(split.toCompanion(true));
      for (final m in members) {
        await db.into(db.billSplitMembers).insert(m.toCompanion(true));
      }
    });
  }

  /// Net amount a specific member is owed by the group (negative = they owe).
  /// Returns `0` if the member has no record for this split.
  Stream<int> netOwedMinor(int splitId, String memberName) {
    return (db.select(db.billSplitMembers)
          ..where((t) => t.splitId.equals(splitId) & t.name.equals(memberName)))
        .watchSingleOrNull()
        .map((member) => member?.netOwedMinor ?? 0);
  }

  /// Settle a member's balance (zero their netOwedMinor and mark isSettled).
  Future<void> settleMember(int splitId, String memberName) async {
    await (db.update(db.billSplitMembers)
          ..where((t) => t.splitId.equals(splitId) & t.name.equals(memberName)))
        .write(BillSplitMembersCompanion(
          netOwedMinor: const Value(0),
          isSettled: const Value(true),
        ));
  }

  /// Settle all members' balances for a given split.
  Future<void> settleAll(int splitId) async {
    await (db.update(db.billSplitMembers)
          ..where((t) => t.splitId.equals(splitId)))
        .write(BillSplitMembersCompanion(
          netOwedMinor: const Value(0),
          isSettled: const Value(true),
        ));
  }

  /// Serialize a split and its members into an encrypted share file.
  /// Returns the file path (local filesystem) or throws on failure.
  Future<String> exportShared({
    required int splitId,
    required String passphrase,
  }) async {
    // Fetch the split and all members
    final split = await (db.select(db.billSplits)..where((t) => t.id.equals(splitId))).getSingle();
    final members = await (db.select(db.billSplitMembers)..where((t) => t.splitId.equals(splitId))).get();

    // Build the JSON payload
    final payload = {
      'splitId': split.id,
      'title': split.title,
      'dateKey': split.dateKey,
      'totalMinor': split.totalMinor,
      'payerAccountId': split.payerAccountId,
      'note': split.note,
      'members': members.map((m) => {
        'name': m.name,
        'shareMinor': m.shareMinor,
        'netOwedMinor': m.netOwedMinor,
        'isSettled': m.isSettled,
        'isPaid': m.isPaid,
        'paidOn': m.paidOn,
      }).toList(),
      'exportedAt': DateTime.now().millisecondsSinceEpoch,
    };

    // Encrypt using the passphrase (AES-256 GCM via the `encrypt` package)
    final encrypted = await _encryptPayload(jsonEncode(payload), passphrase);

    // Write to a well-known location (Downloads/DhanDiary/Shares)
    final dir = await getApplicationDocumentsDirectory();
    final shareDir = Directory('${dir.path}/DhanDiary/Shares');
    if (!shareDir.existsSync()) {
      shareDir.createSync(recursive: true);
    }
    final file = File('${shareDir.path}/split_${splitId}_${DateTime.now().millisecondsSinceEpoch}.dhanShare');
    await file.writeAsBytes(utf8.encode(encrypted));

    return file.path;
  }

  /// Deserialize a shared `.dhanShare` file and merge it into the local database.
  /// The [passphrase] is required to decrypt the payload.
  Future<ImportResult> importShared({
    required String filePath,
    required String passphrase,
  }) async {
    final file = File(filePath);
    if (!file.existsSync()) {
      return ImportResult.failure('File not found: $filePath');
    }

    final encrypted = await file.readAsString();
    final decrypted = await _decryptPayload(encrypted, passphrase);
    final Map<String, dynamic> payload = jsonDecode(decrypted);

    // Validate required fields
    final requiredFields = ['splitId', 'title', 'dateKey', 'totalMinor', 'members'];
    for (final f in requiredFields) {
      if (!payload.containsKey(f)) {
        return ImportResult.failure('Missing required field: $f');
      }
    }

    final splitId = payload['splitId'] as int;
    final title = payload['title'] as String;
    final dateKey = payload['dateKey'] as String;
    final totalMinor = payload['totalMinor'] as int;
    final members = (payload['members'] as List).cast<Map<String, dynamic>>();

    // Check if this split already exists locally
    final existing = await (db.select(db.billSplits)..where((t) => t.id.equals(splitId))).get();
    if (existing.isNotEmpty) {
      // Merge: update the existing split's metadata but keep local member history
      await db.transaction(() async {
        await (db.update(db.billSplits)..where((t) => t.id.equals(splitId)))
            .write(BillSplitsCompanion(
          title: Value(title),
          dateKey: Value(dateKey),
          totalMinor: Value(totalMinor),
          payerAccountId: payload.containsKey('payerAccountId')
              ? Value(payload['payerAccountId'])
              : const Value.absent(),
          note: payload.containsKey('note') ? Value(payload['note']) : const Value.absent(),
        ));

        // Update / add members
        for (final m in members) {
          final name = m['name'] as String;
          final shareMinor = m['shareMinor'] as int?;
          final netOwedMinor = m['netOwedMinor'] as int?;
          final isSettled = m['isSettled'] as bool?;
          final isPaid = m['isPaid'] as bool?;
          final paidOn = m['paidOn'] as String?;

          // Try to find existing member
          final existingMember = await (db.select(db.billSplitMembers)
                ..where(
                  (t) => t.splitId.equals(splitId) & t.name.equals(name),
                ))
              .get();

          if (existingMember.isNotEmpty) {
            // Update existing
            await (db.update(db.billSplitMembers)..where((t) => t.id.equals(existingMember.first.id)))
                .write(BillSplitMembersCompanion(
              shareMinor: shareMinor != null ? Value(shareMinor) : const Value.absent(),
              netOwedMinor: netOwedMinor != null ? Value(netOwedMinor) : const Value.absent(),
              isSettled: isSettled != null ? Value(isSettled) : const Value.absent(),
              isPaid: isPaid != null ? Value(isPaid) : const Value.absent(),
              paidOn: paidOn != null ? Value(paidOn) : const Value.absent(),
            ));
          } else {
            // Insert new member
            await db.into(db.billSplitMembers).insert(
                  BillSplitMembersCompanion.insert(
                splitId: splitId,
                name: name,
                shareMinor: shareMinor ?? 0,
                netOwedMinor: Value(netOwedMinor ?? 0),
                isSettled: Value(isSettled ?? false),
                isPaid: Value(isPaid ?? false),
                paidOn: Value(paidOn ?? ''),
              ),
            );
          }
        }
      });
    } else {
      // Create new split + members
      await db.transaction(() async {
        // Insert the split
        final newSplitId = await db.into(db.billSplits).insert(
              BillSplitsCompanion.insert(
                title: title,
                dateKey: dateKey,
                totalMinor: totalMinor,
                payerAccountId: const Value.absent(),
                createdAt: DateTime.now().millisecondsSinceEpoch,
              ),
            );

        // Insert members
        for (final m in members) {
          final name = m['name'] as String;
          final shareMinor = m['shareMinor'] as int?;
          final netOwedMinor = m['netOwedMinor'] as int?;
          final isSettled = m['isSettled'] as bool?;
          final isPaid = m['isPaid'] as bool?;
          final paidOn = m['paidOn'] as String?;

          await db.into(db.billSplitMembers).insert(
                BillSplitMembersCompanion.insert(
              splitId: newSplitId,
              name: name,
              shareMinor: shareMinor ?? 0,
              netOwedMinor: Value(netOwedMinor ?? 0),
              isSettled: Value(isSettled ?? false),
              isPaid: Value(isPaid ?? false),
              paidOn: Value(paidOn ?? ''),
            ),
          );
        }
      });
    }

    return ImportResult.success('Imported split ID $splitId from shared file');
  }
}

/// Result of importing a shared split file.
class ImportResult {
  final bool success;
  final String message;
  ImportResult(this.success, this.message);
  factory ImportResult.success(String msg) => ImportResult(true, msg);
  factory ImportResult.failure(String msg) => ImportResult(false, msg);
}

/// Helper: encrypt a JSON payload string using AES-256 GCM with the given passphrase.
Future<String> _encryptPayload(String payload, String passphrase) async {
  // Derive a 32-byte key from passphrase (simple padding for compatibility)
  final key = encrypt.Key.fromUtf8(passphrase.padRight(32, '0').substring(0, 32));
  final iv = encrypt.IV.fromLength(16);
  final enc = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.gcm));
  final encrypted = enc.encrypt(payload, iv: iv);
  return encrypted.base64;
}

/// Helper: decrypt a base64-encoded AES-256 GCM payload.
Future<String> _decryptPayload(String encryptedB64, String passphrase) async {
  final key = encrypt.Key.fromUtf8(passphrase.padRight(32, '0').substring(0, 32));
  final iv = encrypt.IV.fromLength(16);
  final enc = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.gcm));
  final encrypted = encrypt.Encrypted.fromBase64(encryptedB64);
  return enc.decrypt(encrypted, iv: iv);
}

/// Helper for updating members in [BillSplitRepository.update].
class BillSplitMemberUpdate {
  final int? id;
  final String name;
  final int shareMinor;
  final bool isPaid;
  final String? paidOn;
  final int netOwedMinor;
  final bool isSettled;

  const BillSplitMemberUpdate({
    this.id,
    required this.name,
    required this.shareMinor,
    required this.isPaid,
    this.paidOn,
    this.netOwedMinor = 0,
    this.isSettled = false,
  });
}
