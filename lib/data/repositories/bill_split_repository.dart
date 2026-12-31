import 'package:drift/drift.dart';

import '../../core/formatting/app_date.dart';
import '../../features/bill_split/share_file_codec.dart';
import '../db/app_database.dart';

/// Result of merging a shared-expense file into the local database.
class SharedImportResult {
  final bool ok;
  final String message;

  /// Splits created locally because no match existed.
  final int added;

  /// Existing splits (same date and title) that were merged.
  final int merged;

  /// Individual members appended to existing splits during a merge.
  final int membersAdded;

  const SharedImportResult({
    required this.ok,
    required this.message,
    this.added = 0,
    this.merged = 0,
    this.membersAdded = 0,
  });

  factory SharedImportResult.failure(String message) =>
      SharedImportResult(ok: false, message: message);
}

/// Repository for shared expenses (bill splits) and their settlement state.
///
/// Balance convention:
/// - A member's `netOwedMinor` is negative when they still owe their share
///   and zero once settled (or positive if they were overpaid).
/// - A split's `owedMinor` is the positive amount still receivable from
///   members, and `isSettled` is true when it has members and every member
///   is settled.
class BillSplitRepository {
  final AppDatabase db;
  BillSplitRepository(this.db);

  /// Watch all bill splits, newest first.
  Stream<List<BillSplit>> watchAll() {
    return (db.select(
      db.billSplits,
    )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).watch();
  }

  /// Get all bill splits, newest first.
  Future<List<BillSplit>> getAll() {
    return (db.select(
      db.billSplits,
    )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).get();
  }

  /// Get a single bill split by ID.
  Future<BillSplit?> byId(int id) {
    return (db.select(
      db.billSplits,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// Watch a single bill split by ID.
  Stream<BillSplit?> watchById(int id) {
    return (db.select(
      db.billSplits,
    )..where((t) => t.id.equals(id))).watchSingleOrNull();
  }

  /// Watch members for a given split.
  Stream<List<BillSplitMember>> watchMembers(int splitId) {
    return (db.select(db.billSplitMembers)
          ..where((t) => t.splitId.equals(splitId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  /// Watch all shared splits, newest first.
  Stream<List<BillSplit>> watchSharedSplits() => watchAll();

  /// Outstanding amount still owed to the user for a split (never negative).
  Stream<int> watchSharedBalance(int splitId) {
    return watchMembers(splitId).map(_outstandingOf);
  }

  /// Creates a split and its members in one transaction and computes each
  /// member's balance plus the split's outstanding total / settled flag.
  Future<int> create({
    required String title,
    required String dateKey,
    required int totalMinor,
    required int? payerAccountId,
    required String? note,
    required List<BillSplitMembersCompanion> members,
  }) async {
    return db.transaction(() async {
      final prepared = members.map((m) {
        final paid = m.isPaid.present ? m.isPaid.value : false;
        final share = m.shareMinor.value;
        return m.copyWith(
          isPaid: Value(paid),
          netOwedMinor: Value(paid ? 0 : -share),
          isSettled: Value(paid),
        );
      }).toList();
      final owed = prepared
          .where((m) => !m.isPaid.value)
          .fold<int>(0, (sum, m) => sum + m.shareMinor.value);
      final settled =
          prepared.isNotEmpty && prepared.every((m) => m.isPaid.value);

      final splitId = await db
          .into(db.billSplits)
          .insert(
            BillSplitsCompanion.insert(
              title: title,
              dateKey: dateKey,
              totalMinor: totalMinor,
              payerAccountId: payerAccountId == null
                  ? const Value.absent()
                  : Value(payerAccountId),
              note: note == null ? const Value.absent() : Value(note),
              createdAt: DateTime.now().millisecondsSinceEpoch,
              owedMinor: Value(owed),
              isSettled: Value(settled),
            ),
          );
      for (final m in prepared) {
        await db
            .into(db.billSplitMembers)
            .insert(m.copyWith(splitId: Value(splitId)));
      }
      return splitId;
    });
  }

  /// Get members for a given split.
  Future<List<BillSplitMember>> getMembers(int splitId) {
    return (db.select(db.billSplitMembers)
          ..where((t) => t.splitId.equals(splitId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  /// Update a bill split and its members, keeping balance fields in sync.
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
      await (db.update(
        db.billSplits,
      )..where((t) => t.id.equals(splitId))).write(
        BillSplitsCompanion(
          title: Value(title),
          dateKey: Value(dateKey),
          totalMinor: Value(totalMinor),
          payerAccountId: Value(payerAccountId),
          note: Value(note),
        ),
      );

      final existingMembers = await getMembers(splitId);
      final existingIds = existingMembers.map((m) => m.id).toSet();
      final updatedIds = <int>{};

      for (final m in members) {
        final netOwed = m.isPaid ? 0 : -m.shareMinor;
        if (m.id != null && existingIds.contains(m.id)) {
          updatedIds.add(m.id!);
          await (db.update(
            db.billSplitMembers,
          )..where((t) => t.id.equals(m.id!))).write(
            BillSplitMembersCompanion(
              name: Value(m.name),
              shareMinor: Value(m.shareMinor),
              isPaid: Value(m.isPaid),
              paidOn: Value(m.isPaid ? m.paidOn : null),
              netOwedMinor: Value(netOwed),
              isSettled: Value(m.isPaid),
            ),
          );
        } else {
          final id = await db
              .into(db.billSplitMembers)
              .insert(
                BillSplitMembersCompanion.insert(
                  splitId: splitId,
                  name: m.name,
                  shareMinor: m.shareMinor,
                  isPaid: Value(m.isPaid),
                  paidOn: Value(m.isPaid ? m.paidOn : null),
                  netOwedMinor: Value(netOwed),
                  isSettled: Value(m.isPaid),
                ),
              );
          updatedIds.add(id);
        }
      }

      final toDelete = existingIds.difference(updatedIds);
      for (final id in toDelete) {
        await (db.delete(
          db.billSplitMembers,
        )..where((t) => t.id.equals(id))).go();
      }
      await _syncSplitTotals(splitId);
    });
  }

  /// Update a single member's paid status and paidOn date.
  Future<void> updateMemberPaid({
    required int memberId,
    required bool isPaid,
    String? paidOn,
  }) async {
    await db.transaction(() async {
      final member = await (db.select(
        db.billSplitMembers,
      )..where((t) => t.id.equals(memberId))).getSingleOrNull();
      if (member == null) return;
      await (db.update(
        db.billSplitMembers,
      )..where((t) => t.id.equals(memberId))).write(
        BillSplitMembersCompanion(
          isPaid: Value(isPaid),
          paidOn: Value(isPaid ? paidOn : null),
          netOwedMinor: Value(isPaid ? 0 : -member.shareMinor),
          isSettled: Value(isPaid),
        ),
      );
      await _syncSplitTotals(member.splitId);
    });
  }

  /// Marks a member settled/unsettled and recalculates balances.
  Future<void> setMemberSettled(int memberId, bool settled) async {
    await db.transaction(() async {
      final member = await (db.select(
        db.billSplitMembers,
      )..where((t) => t.id.equals(memberId))).getSingleOrNull();
      if (member == null) return;
      final paidOn = settled ? (member.paidOn ?? _todayKey()) : null;
      await (db.update(
        db.billSplitMembers,
      )..where((t) => t.id.equals(memberId))).write(
        BillSplitMembersCompanion(
          isPaid: Value(settled),
          paidOn: Value(paidOn),
          netOwedMinor: Value(settled ? 0 : -member.shareMinor),
          isSettled: Value(settled),
        ),
      );
      await _syncSplitTotals(member.splitId);
    });
  }

  /// Delete a bill split and its members.
  Future<void> delete(int splitId) {
    return db.transaction(() async {
      await (db.delete(
        db.billSplitMembers,
      )..where((t) => t.splitId.equals(splitId))).go();
      await (db.delete(db.billSplits)..where((t) => t.id.equals(splitId))).go();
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
    await db.transaction(() async {
      final rows =
          await (db.select(db.billSplitMembers)..where(
                (t) => t.splitId.equals(splitId) & t.name.equals(memberName),
              ))
              .get();
      final today = _todayKey();
      for (final m in rows) {
        await (db.update(
          db.billSplitMembers,
        )..where((t) => t.id.equals(m.id))).write(
          BillSplitMembersCompanion(
            isPaid: const Value(true),
            paidOn: Value(m.paidOn ?? today),
            netOwedMinor: const Value(0),
            isSettled: const Value(true),
          ),
        );
      }
      await _syncSplitTotals(splitId);
    });
  }

  /// Settle all members' balances for a given split.
  Future<void> settleAll(int splitId) async {
    await db.transaction(() async {
      final rows = await getMembers(splitId);
      final today = _todayKey();
      for (final m in rows) {
        await (db.update(
          db.billSplitMembers,
        )..where((t) => t.id.equals(m.id))).write(
          BillSplitMembersCompanion(
            isPaid: const Value(true),
            paidOn: Value(m.paidOn ?? today),
            netOwedMinor: const Value(0),
            isSettled: const Value(true),
          ),
        );
      }
      await _syncSplitTotals(splitId);
    });
  }

  /// Encrypts one split (without device-local ids or account references) into
  /// a `.dhanShare` file payload protected by [passphrase].
  Future<Uint8List> exportSharedBytes({
    required int splitId,
    required String passphrase,
  }) async {
    final split = await byId(splitId);
    if (split == null) {
      throw const ShareFileException('That shared expense no longer exists.');
    }
    final members = await getMembers(splitId);
    final payload = <String, dynamic>{
      'format': ShareFileCodec.payloadFormat,
      'version': ShareFileCodec.payloadVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'splits': [
        <String, dynamic>{
          'title': split.title,
          'dateKey': split.dateKey,
          'totalMinor': split.totalMinor,
          'note': split.note,
          'members': [
            for (final m in members)
              <String, dynamic>{
                'name': m.name,
                'shareMinor': m.shareMinor,
                'isPaid': m.isPaid,
                'paidOn': m.paidOn,
              },
          ],
        },
      ],
    };
    return ShareFileCodec.encrypt(payload, passphrase);
  }

  /// Decrypts and merges a `.dhanShare` file into the local database.
  ///
  /// Splits are matched by `dateKey` + title (case-insensitive, trimmed), so
  /// the same title may exist on different dates. Re-importing the same file
  /// is idempotent; existing local members and settled state are preserved,
  /// and members from the file are added or merged in.
  Future<SharedImportResult> importSharedBytes({
    required Uint8List bytes,
    required String passphrase,
  }) async {
    try {
      final payload = await ShareFileCodec.decrypt(bytes, passphrase);
      final incomingSplits = _parseSharedPayload(payload);
      return await db.transaction(() async {
        var added = 0;
        var merged = 0;
        var membersAdded = 0;
        for (final incoming in incomingSplits) {
          final sameDate = await (db.select(
            db.billSplits,
          )..where((t) => t.dateKey.equals(incoming.dateKey))).get();
          BillSplit? existing;
          final wanted = _normalizeTitle(incoming.title);
          for (final s in sameDate) {
            if (_normalizeTitle(s.title) == wanted) {
              existing = s;
              break;
            }
          }

          if (existing == null) {
            final splitId = await db
                .into(db.billSplits)
                .insert(
                  BillSplitsCompanion.insert(
                    title: incoming.title,
                    dateKey: incoming.dateKey,
                    totalMinor: incoming.totalMinor,
                    payerAccountId: const Value.absent(),
                    note: incoming.note == null
                        ? const Value.absent()
                        : Value(incoming.note),
                    createdAt: DateTime.now().millisecondsSinceEpoch,
                  ),
                );
            for (final m in incoming.members) {
              await _insertIncomingMember(splitId, m);
            }
            await _syncSplitTotals(splitId);
            added++;
          } else {
            await (db.update(
              db.billSplits,
            )..where((t) => t.id.equals(existing!.id))).write(
              BillSplitsCompanion(
                totalMinor: Value(incoming.totalMinor),
                note: incoming.note == null
                    ? const Value.absent()
                    : Value(incoming.note),
              ),
            );
            final localMembers = await getMembers(existing.id);
            for (final m in incoming.members) {
              BillSplitMember? local;
              final wantedName = _normalizeName(m.name);
              for (final lm in localMembers) {
                if (_normalizeName(lm.name) == wantedName) {
                  local = lm;
                  break;
                }
              }
              if (local == null) {
                await _insertIncomingMember(existing.id, m);
                membersAdded++;
              } else {
                final isPaid = local.isPaid || m.isPaid;
                await (db.update(
                  db.billSplitMembers,
                )..where((t) => t.id.equals(local!.id))).write(
                  BillSplitMembersCompanion(
                    shareMinor: Value(m.shareMinor),
                    isPaid: Value(isPaid),
                    paidOn: Value(
                      isPaid ? (local.paidOn ?? m.paidOn ?? _todayKey()) : null,
                    ),
                    netOwedMinor: Value(isPaid ? 0 : -m.shareMinor),
                    isSettled: Value(isPaid),
                  ),
                );
              }
            }
            await _syncSplitTotals(existing.id);
            merged++;
          }
        }
        return SharedImportResult(
          ok: true,
          message: 'Imported shared expenses.',
          added: added,
          merged: merged,
          membersAdded: membersAdded,
        );
      });
    } on ShareFileException catch (e) {
      return SharedImportResult.failure(e.message);
    } catch (e) {
      return SharedImportResult.failure(
        'Could not import that shared expense file: $e',
      );
    }
  }

  Future<void> _insertIncomingMember(int splitId, _IncomingMember m) async {
    final paid = m.isPaid;
    await db
        .into(db.billSplitMembers)
        .insert(
          BillSplitMembersCompanion.insert(
            splitId: splitId,
            name: m.name,
            shareMinor: m.shareMinor,
            isPaid: Value(paid),
            paidOn: Value(paid ? (m.paidOn ?? _todayKey()) : null),
            netOwedMinor: Value(paid ? 0 : -m.shareMinor),
            isSettled: Value(paid),
          ),
        );
  }

  Future<void> _syncSplitTotals(int splitId) async {
    final members = await getMembers(splitId);
    final owed = _outstandingOf(members);
    final settled = members.isNotEmpty && members.every((m) => m.isPaid);
    await (db.update(db.billSplits)..where((t) => t.id.equals(splitId))).write(
      BillSplitsCompanion(owedMinor: Value(owed), isSettled: Value(settled)),
    );
  }

  static int _outstandingOf(List<BillSplitMember> members) => members
      .where((m) => !m.isPaid)
      .fold<int>(0, (sum, m) => sum + m.shareMinor);

  static String _normalizeTitle(String value) => value.trim().toLowerCase();
  static String _normalizeName(String value) => value.trim().toLowerCase();
  static String _todayKey() => AppDate.dateKey(DateTime.now());

  static final RegExp _dateKeyRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static List<_IncomingSplit> _parseSharedPayload(
    Map<String, dynamic> payload,
  ) {
    if (payload['format'] != ShareFileCodec.payloadFormat) {
      throw const ShareFileException(ShareFileCodec.damagedMessage);
    }
    final version = payload['version'];
    if (version is! int || version < 1) {
      throw const ShareFileException(ShareFileCodec.damagedMessage);
    }
    if (version > ShareFileCodec.payloadVersion) {
      throw const ShareFileException(
        'This shared expense file was made by a newer version of Dhan Diary.',
      );
    }
    final splitsRaw = payload['splits'];
    if (splitsRaw is! List || splitsRaw.isEmpty || splitsRaw.length > 500) {
      throw const ShareFileException(ShareFileCodec.damagedMessage);
    }

    final splits = <_IncomingSplit>[];
    for (final raw in splitsRaw) {
      if (raw is! Map) {
        throw const ShareFileException(ShareFileCodec.damagedMessage);
      }
      final map = Map<String, dynamic>.from(raw);

      final titleRaw = map['title'];
      final title = titleRaw is String ? titleRaw.trim() : '';
      if (title.isEmpty || title.length > 120) {
        throw const ShareFileException(ShareFileCodec.damagedMessage);
      }

      final dateKey = map['dateKey'];
      if (dateKey is! String ||
          !_dateKeyRe.hasMatch(dateKey) ||
          !_isRealDate(dateKey)) {
        throw const ShareFileException(ShareFileCodec.damagedMessage);
      }

      final total = map['totalMinor'];
      if (total is! int || total <= 0 || total > 1000000000000000) {
        throw const ShareFileException(ShareFileCodec.damagedMessage);
      }

      final noteRaw = map['note'];
      if (noteRaw != null && (noteRaw is! String || noteRaw.length > 500)) {
        throw const ShareFileException(ShareFileCodec.damagedMessage);
      }

      final membersRaw = map['members'];
      if (membersRaw is! List || membersRaw.length > 50) {
        throw const ShareFileException(ShareFileCodec.damagedMessage);
      }

      final members = <_IncomingMember>[];
      final names = <String>{};
      var shareSum = 0;
      for (final memberRaw in membersRaw) {
        if (memberRaw is! Map) {
          throw const ShareFileException(ShareFileCodec.damagedMessage);
        }
        final m = Map<String, dynamic>.from(memberRaw);
        final nameRaw = m['name'];
        final name = nameRaw is String ? nameRaw.trim() : '';
        if (name.isEmpty || name.length > 80) {
          throw const ShareFileException(ShareFileCodec.damagedMessage);
        }
        if (!names.add(_normalizeName(name))) {
          throw const ShareFileException(
            'This shared expense file has duplicate member names.',
          );
        }
        final share = m['shareMinor'];
        if (share is! int || share < 0) {
          throw const ShareFileException(ShareFileCodec.damagedMessage);
        }
        shareSum += share;
        if (shareSum > total) {
          throw const ShareFileException(
            'This shared expense file has shares larger than its total.',
          );
        }
        final paidRaw = m['isPaid'];
        if (paidRaw != null && paidRaw is! bool) {
          throw const ShareFileException(ShareFileCodec.damagedMessage);
        }
        final paidOnRaw = m['paidOn'];
        if (paidOnRaw != null &&
            (paidOnRaw is! String || paidOnRaw.length > 20)) {
          throw const ShareFileException(ShareFileCodec.damagedMessage);
        }
        members.add(
          _IncomingMember(
            name: name,
            shareMinor: share,
            isPaid: paidRaw == true,
            paidOn: paidOnRaw is String && paidOnRaw.isNotEmpty
                ? paidOnRaw
                : null,
          ),
        );
      }
      if (members.isNotEmpty && shareSum != total) {
        throw const ShareFileException(
          'This shared expense file has shares that do not add up to its total.',
        );
      }
      splits.add(
        _IncomingSplit(
          title: title,
          dateKey: dateKey,
          totalMinor: total,
          note: noteRaw is String && noteRaw.trim().isNotEmpty
              ? noteRaw.trim()
              : null,
          members: members,
        ),
      );
    }
    return splits;
  }

  static bool _isRealDate(String dateKey) {
    final parts = dateKey.split('-');
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return false;
    final date = DateTime(y, m, d);
    return date.year == y && date.month == m && date.day == d;
  }
}

class _IncomingSplit {
  final String title;
  final String dateKey;
  final int totalMinor;
  final String? note;
  final List<_IncomingMember> members;

  const _IncomingSplit({
    required this.title,
    required this.dateKey,
    required this.totalMinor,
    required this.note,
    required this.members,
  });
}

class _IncomingMember {
  final String name;
  final int shareMinor;
  final bool isPaid;
  final String? paidOn;

  const _IncomingMember({
    required this.name,
    required this.shareMinor,
    required this.isPaid,
    required this.paidOn,
  });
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
    this.isPaid = false,
    this.paidOn,
    this.netOwedMinor = 0,
    this.isSettled = false,
  });
}
