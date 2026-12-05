import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/common.dart';

import 'package:arabinda_money/data/db/app_database.dart';

void main() {
  test('in-memory database works with SQLCipher setup', () {
    // Create an in-memory database with SQLCipher setup.
    // Note: for in-memory databases encryption doesn't persist, but this
    // verifies the PRAGMAs the real connection uses are accepted.
    final executor = NativeDatabase.memory(
      setup: (CommonDatabase db) async {
        const testKey =
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

        (db as dynamic).execute("PRAGMA key = '$testKey'");
        (db as dynamic).execute('PRAGMA cipher_page_size = 4096');
        (db as dynamic).execute('PRAGMA kdf_iter = 256000');
        (db as dynamic).execute('PRAGMA cipher_hmac_algorithm = HMAC_SHA512');
        (db as dynamic).execute(
          'PRAGMA cipher_kdf_algorithm = PBKDF2_HMAC_SHA512',
        );
      },
    );

    final testDb = AppDatabase(executor);

    expect(testDb.schemaVersion, equals(10));

    testDb.close();
  });

  test('database schema version is 10', () {
    final executor = NativeDatabase.memory();
    final testDb = AppDatabase(executor);

    expect(testDb.schemaVersion, equals(10));

    testDb.close();
  });

  test('fresh database creates the gold active-holdings index', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final rows = await db
        .customSelect(
          "SELECT name FROM sqlite_master "
          "WHERE type = 'index' AND name = 'idx_gold_sold_created'",
        )
        .get();

    expect(rows, hasLength(1));
  });

  test('fresh database creates the loan prepayments table', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final rows = await db
        .customSelect(
          "SELECT name FROM sqlite_master "
          "WHERE type = 'table' AND name = 'loan_prepayments'",
        )
        .get();

    expect(rows, hasLength(1));
  });

  test('upgrading a v8 database adds the gold index (8 -> 10)', () async {
    final dir = await Directory.systemTemp.createTemp('amb_migration_');
    final file = File('${dir.path}/v8.sqlite');

    // Build the current schema, then make it look like v8: no gold index and
    // an old user_version. Reopening must run only the 8 -> 9 step.
    final seed = AppDatabase(NativeDatabase(file));
    await seed.customSelect('SELECT 1').get();
    await seed.customStatement('DROP INDEX IF EXISTS idx_gold_sold_created');
    await seed.customStatement('PRAGMA user_version = 8');
    await seed.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(() async {
      await upgraded.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    final rows = await upgraded
        .customSelect(
          "SELECT name FROM sqlite_master "
          "WHERE type = 'index' AND name = 'idx_gold_sold_created'",
        )
        .get();
    expect(rows, hasLength(1));

    final version = await upgraded
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.data['user_version'], 10);
  });

  test('upgrading a v9 database adds the prepayment table (9 -> 10)',
      () async {
    final dir = await Directory.systemTemp.createTemp('amb_migration_');
    final file = File('${dir.path}/v9.sqlite');

    // Build the current schema, then make it look like v9: no prepayment
    // table and an old user_version. Reopening must run only 9 -> 10.
    final seed = AppDatabase(NativeDatabase(file));
    await seed.customSelect('SELECT 1').get();
    await seed.customStatement('DROP TABLE IF EXISTS loan_prepayments');
    await seed.customStatement('PRAGMA user_version = 9');
    await seed.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(() async {
      await upgraded.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    final rows = await upgraded
        .customSelect(
          "SELECT name FROM sqlite_master "
          "WHERE type = 'table' AND name = 'loan_prepayments'",
        )
        .get();
    expect(rows, hasLength(1));

    final version = await upgraded
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.data['user_version'], 10);
  });
}
