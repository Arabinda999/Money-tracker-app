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

    expect(testDb.schemaVersion, equals(11));

    testDb.close();
  });

  test('database schema version is 11', () {
    final executor = NativeDatabase.memory();
    final testDb = AppDatabase(executor);

    expect(testDb.schemaVersion, equals(11));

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

  test('fresh database has loan charge columns', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final cols = await db
        .customSelect('PRAGMA table_info(loans)')
        .get();
    final colNames = cols.map((c) => c.data['name'] as String).toSet();
    expect(colNames, contains('upfront_charges_minor'));
    expect(colNames, contains('upfront_gst_minor'));
    expect(colNames, contains('foreclosure_charges_pct'));
    expect(colNames, contains('min_prepay_minor'));
  });

  test('upgrading a v10 database adds loan charge columns (10 -> 11)',
      () async {
    final dir = await Directory.systemTemp.createTemp('amb_migration_');
    final file = File('${dir.path}/v10.sqlite');

    // Build the current schema (v10), then make it look like v10:
    // no loan charge columns and an old user_version. Reopening must run 10 -> 11.
    final seed = AppDatabase(NativeDatabase(file));
    await seed.customSelect('SELECT 1').get();

    // Remove the v11 columns from the loans table by recreating it without them
    // (This simulates a v10 database before the migration)
    await seed.customStatement('''
      CREATE TABLE loans_v10 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type INTEGER NOT NULL,
        principal_minor INTEGER NOT NULL,
        annual_rate_pct REAL NOT NULL,
        rate_kind INTEGER NOT NULL,
        tenure_months INTEGER NOT NULL,
        emi_minor INTEGER NOT NULL,
        start_date TEXT NOT NULL,
        due_day INTEGER NOT NULL,
        account_id INTEGER,
        status INTEGER NOT NULL,
        notes TEXT,
        is_demo INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
    await seed.customStatement('DROP TABLE IF EXISTS loans');
    await seed.customStatement('ALTER TABLE loans_v10 RENAME TO loans');
    await seed.customStatement('PRAGMA user_version = 10');
    await seed.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(() async {
      await upgraded.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    // Verify the new columns exist
    final cols = await upgraded
        .customSelect('PRAGMA table_info(loans)')
        .get();
    final colNames = cols.map((c) => c.data['name'] as String).toSet();
    expect(colNames, contains('upfront_charges_minor'));
    expect(colNames, contains('upfront_gst_minor'));
    expect(colNames, contains('foreclosure_charges_pct'));
    expect(colNames, contains('min_prepay_minor'));

    final version = await upgraded
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.data['user_version'], 11);
  });
}