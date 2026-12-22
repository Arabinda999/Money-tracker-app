import 'package:drift/drift.dart';

import '../../core/formatting/app_date.dart';
import '../../domain/models/enums.dart';
import '../db/app_database.dart';

/// Local CRUD for UPI autopay / mandate rows (roadmap B6).
///
/// Rows stay on this device and travel only through the existing encrypted
/// backup/restore (and folder sync snapshots, which copy every non-`sync_*`
/// table). Nothing here talks to a bank, NPCI or UPI app.
class UpiMandateRepository {
  final AppDatabase db;
  UpiMandateRepository(this.db);

  Stream<List<UpiMandate>> watchAll() =>
      (db.select(db.upiMandates)..orderBy([
            (m) => OrderingTerm.desc(m.isActive),
            (m) => OrderingTerm.asc(m.anchorDateKey),
            (m) => OrderingTerm.asc(m.id),
          ]))
          .watch();

  Future<List<UpiMandate>> allOnce() =>
      (db.select(db.upiMandates)..orderBy([
            (m) => OrderingTerm.desc(m.isActive),
            (m) => OrderingTerm.asc(m.anchorDateKey),
            (m) => OrderingTerm.asc(m.id),
          ]))
          .get();

  Future<UpiMandate?> byId(int id) => (db.select(
    db.upiMandates,
  )..where((m) => m.id.equals(id))).getSingleOrNull();

  Future<int> create({
    required String merchant,
    required int amountMinor,
    required MandateFrequency frequency,
    required DateTime anchorDate,
    String? note,
    bool isActive = true,
    bool isFromStatement = false,
    bool isDemo = false,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final row = await db
        .into(db.upiMandates)
        .insertReturning(
          UpiMandatesCompanion.insert(
            merchant: merchant.trim(),
            amountMinor: Value(amountMinor),
            frequency: Value(frequency),
            anchorDateKey: AppDate.dateKey(anchorDate),
            note: Value(note),
            isActive: Value(isActive),
            isFromStatement: Value(isFromStatement),
            isDemo: Value(isDemo),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return row.id;
  }

  /// Overwrites every editable field (the editor sheet saves the whole form).
  Future<void> updateFields({
    required int id,
    required String merchant,
    required int amountMinor,
    required MandateFrequency frequency,
    required DateTime anchorDate,
    required String? note,
    required bool isActive,
  }) async {
    await (db.update(db.upiMandates)..where((m) => m.id.equals(id))).write(
      UpiMandatesCompanion(
        merchant: Value(merchant.trim()),
        amountMinor: Value(amountMinor),
        frequency: Value(frequency),
        anchorDateKey: Value(AppDate.dateKey(anchorDate)),
        note: Value(note),
        isActive: Value(isActive),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> setActive(int id, bool isActive) async {
    await (db.update(db.upiMandates)..where((m) => m.id.equals(id))).write(
      UpiMandatesCompanion(
        isActive: Value(isActive),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> delete(int id) async {
    await (db.delete(db.upiMandates)..where((m) => m.id.equals(id))).go();
  }
}
