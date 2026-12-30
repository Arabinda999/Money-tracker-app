import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/common.dart';

import 'package:dhan_diary/data/db/app_database.dart';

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

    expect(testDb.schemaVersion, equals(18));

    testDb.close();
  });

  test('database schema version is 17', () {
    final executor = NativeDatabase.memory();
    final testDb = AppDatabase(executor);

    expect(testDb.schemaVersion, equals(18));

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

    final cols = await db.customSelect('PRAGMA table_info(loans)').get();
    final colNames = cols.map((c) => c.data['name'] as String).toSet();
    expect(colNames, contains('upfront_charges_minor'));
    expect(colNames, contains('upfront_gst_minor'));
    expect(colNames, contains('foreclosure_charges_pct'));
    expect(colNames, contains('min_prepay_minor'));
  });

  test(
    'upgrading a v10 database adds loan charge columns and current schema (10 -> 17)',
    () async {
      final dir = await Directory.systemTemp.createTemp('amb_migration_');
      final file = File('${dir.path}/v10.sqlite');

      // Build the current schema (v10), then make it look like v10:
      // no loan charge columns, no v12 goals/profiles columns, and old user_version.
      // Reopening must run 10 -> 11 (loan charges) then 11 -> 12 (wealth hub).
      final seed = AppDatabase(NativeDatabase(file));
      await seed.customSelect('SELECT 1').get();

      // Remove the v11/v12 columns from loans by recreating it in v10 form.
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

      // Recreate goals in v10 form (before v12 additions).
      await seed.customStatement('''
      CREATE TABLE goals_v10 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        target_minor INTEGER NOT NULL,
        deadline TEXT,
        emoji TEXT NOT NULL DEFAULT '🎯',
        color_value INTEGER NOT NULL DEFAULT 3115499,
        status INTEGER NOT NULL DEFAULT 0,
        note TEXT,
        created_at INTEGER NOT NULL
      )
    ''');
      await seed.customStatement('DROP TABLE IF EXISTS goals');
      await seed.customStatement('ALTER TABLE goals_v10 RENAME TO goals');

      // Recreate profiles in true v10/v11 form — risk_profile, emergency fund
      // etc. did NOT exist before v12.
      await seed.customStatement('''
      CREATE TABLE profiles_v10 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        photo_path TEXT,
        monthly_income_minor INTEGER NOT NULL DEFAULT 0,
        income_day INTEGER NOT NULL DEFAULT 1,
        currency TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
      await seed.customStatement('DROP TABLE IF EXISTS profiles');
      await seed.customStatement('ALTER TABLE profiles_v10 RENAME TO profiles');

      await seed.customStatement('PRAGMA user_version = 10');
      await seed.close();

      final upgraded = AppDatabase(NativeDatabase(file));
      addTearDown(() async {
        await upgraded.close();
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      // Verify v11 loan charge columns exist
      final loanCols = await upgraded
          .customSelect('PRAGMA table_info(loans)')
          .get();
      final loanColNames = loanCols
          .map((c) => c.data['name'] as String)
          .toSet();
      expect(loanColNames, contains('upfront_charges_minor'));
      expect(loanColNames, contains('upfront_gst_minor'));
      expect(loanColNames, contains('foreclosure_charges_pct'));
      expect(loanColNames, contains('min_prepay_minor'));

      // Verify v12 goals columns exist
      final goalCols = await upgraded
          .customSelect('PRAGMA table_info(goals)')
          .get();
      final goalColNames = goalCols
          .map((c) => c.data['name'] as String)
          .toSet();
      expect(goalColNames, contains('expected_return_pct'));
      expect(goalColNames, contains('inflation_pct'));
      expect(goalColNames, contains('planned_monthly_minor'));
      expect(goalColNames, contains('is_paused'));
      expect(goalColNames, contains('priority'));
      expect(goalColNames, contains('achieved_at'));
      expect(goalColNames, contains('linked_asset_id'));

      // Verify v12 profiles columns exist
      final profileCols = await upgraded
          .customSelect('PRAGMA table_info(profiles)')
          .get();
      final profileColNames = profileCols
          .map((c) => c.data['name'] as String)
          .toSet();
      expect(profileColNames, contains('nickname'));
      expect(profileColNames, contains('tagline'));
      expect(profileColNames, contains('dob'));
      expect(profileColNames, contains('occupation'));
      expect(profileColNames, contains('city'));
      expect(profileColNames, contains('phone'));
      expect(profileColNames, contains('email'));
      expect(profileColNames, contains('updated_at'));

      // Verify assets table exists
      final tables = await upgraded
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'assets'",
          )
          .get();
      expect(tables, hasLength(1));

      final version = await upgraded
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data['user_version'], 18);
    },
  );

  test(
    'v13 repairs malformed date keys from the epoch without deleting rows',
    () async {
      final dir = await Directory.systemTemp.createTemp('amb_datekey_');
      final file = File('${dir.path}/v12.sqlite');

      final seed = AppDatabase(NativeDatabase(file));
      await seed.customSelect('SELECT 1').get();
      await seed.customStatement(
        'INSERT INTO accounts (id, name, type, opening_balance_minor, emoji, '
        'color_value, sort_order, is_archived, is_demo, created_at) '
        "VALUES (1, 'Cash', 0, 0, '💵', 0, 0, 0, 0, 0)",
      );
      final epoch = DateTime(2026, 12, 7, 10).millisecondsSinceEpoch;
      await seed.customStatement(
        'INSERT INTO transactions (kind, amount_minor, account_id, date_key, '
        'occurred_at, currency, fx_rate, is_demo, source, created_at, updated_at) '
        "VALUES (0, 12345, 1, '07/12/2026', $epoch, 'INR', 1, 0, 0, $epoch, $epoch)",
      );
      await seed.customStatement('PRAGMA user_version = 12');
      await seed.close();

      final upgraded = AppDatabase(NativeDatabase(file));
      addTearDown(() async {
        await upgraded.close();
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final row = await upgraded
          .customSelect('SELECT date_key FROM transactions')
          .getSingle();
      expect(row.data['date_key'], '2026-12-07');
    },
  );

  test(
    'v14 adds asset attachment columns and keeps existing receipt rows',
    () async {
      final dir = await Directory.systemTemp.createTemp('amb_attach_mig_');
      final file = File('${dir.path}/v13.sqlite');

      final seed = AppDatabase(NativeDatabase(file));
      await seed.customSelect('SELECT 1').get();
      await seed.customStatement(
        'INSERT INTO accounts (id, name, type, opening_balance_minor, emoji, '
        'color_value, sort_order, is_archived, is_demo, created_at) '
        "VALUES (1, 'Cash', 0, 0, '💵', 0, 0, 0, 0, 0)",
      );
      final epoch = DateTime(2026, 12, 7, 10).millisecondsSinceEpoch;
      await seed.customStatement(
        'INSERT INTO attachments (id, transaction_id, file_path, kind, created_at) '
        "VALUES (1, NULL, '/old/receipt.jpg', 0, $epoch)",
      );
      await seed.customStatement('PRAGMA user_version = 13');
      await seed.close();

      final upgraded = AppDatabase(NativeDatabase(file));
      addTearDown(() async {
        await upgraded.close();
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final cols = await upgraded
          .customSelect('PRAGMA table_info(attachments)')
          .get();
      final names = cols.map((c) => c.data['name'] as String).toSet();
      expect(
        names,
        containsAll(['asset_id', 'label', 'mime_type', 'byte_size']),
      );

      final row = await upgraded
          .customSelect(
            'SELECT file_path, asset_id, byte_size FROM attachments',
          )
          .getSingle();
      expect(row.data['file_path'], '/old/receipt.jpg');
      expect(row.data['asset_id'], isNull);
      expect(row.data['byte_size'], 0);
    },
  );

  test(
    'v15 migration creates sync metadata, outbox, conflicts, devices, snapshots tables',
    () async {
      final dir = await Directory.systemTemp.createTemp('amb_sync_mig_');
      final file = File('${dir.path}/v14.sqlite');

      final seed = AppDatabase(NativeDatabase(file));
      await seed.customSelect('SELECT 1').get();
      await seed.customStatement('PRAGMA user_version = 14');
      await seed.close();

      final upgraded = AppDatabase(NativeDatabase(file));
      addTearDown(() async {
        await upgraded.close();
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final tables = await upgraded
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'sync_%'",
          )
          .get();
      final tableNames = tables.map((r) => r.data['name'] as String).toSet();

      expect(
        tableNames,
        containsAll([
          'sync_records',
          'sync_outbox',
          'sync_kv',
          'sync_conflicts',
          'sync_devices',
          'sync_snapshots',
        ]),
      );
    },
  );

  test(
    'v16 adds loan deleted_at tombstone without touching existing loans',
    () async {
      final dir = await Directory.systemTemp.createTemp('amb_loan_tomb_');
      final file = File('${dir.path}/v15.sqlite');

      final seed = AppDatabase(NativeDatabase(file));
      await seed.customSelect('SELECT 1').get();
      // Simulate a v15 database: remove the new column physically.
      await seed.customStatement('ALTER TABLE loans DROP COLUMN deleted_at');
      await seed.customStatement(
        'INSERT INTO loans (id, name, type, principal_minor, annual_rate_pct, '
        'rate_kind, tenure_months, emi_minor, start_date, due_day, account_id, '
        'status, notes, is_demo, created_at) '
        "VALUES (7, 'Legacy Loan', 1, 5000000, 11.5, 0, 24, 235000, "
        "'2026-01-10', 10, NULL, 0, NULL, 0, 1)",
      );
      await seed.customStatement('PRAGMA user_version = 15');
      await seed.close();

      final upgraded = AppDatabase(NativeDatabase(file));
      addTearDown(() async {
        await upgraded.close();
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final cols = await upgraded
          .customSelect('PRAGMA table_info(loans)')
          .get();
      expect(
        cols.map((c) => c.data['name']).toSet(),
        contains('deleted_at'),
      );
      final row = await upgraded
          .customSelect('SELECT name, deleted_at FROM loans WHERE id = 7')
          .getSingle();
      expect(row.data['name'], 'Legacy Loan');
      expect(row.data['deleted_at'], isNull);
      final version = await upgraded
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data['user_version'], 18);
    },
  );

  test(
    'v17 adds the UPI mandates table without touching existing rows',
    () async {
      final dir = await Directory.systemTemp.createTemp('amb_upi_mandate_mig_');
      final file = File('${dir.path}/v16.sqlite');

      final seed = AppDatabase(NativeDatabase(file));
      await seed.customSelect('SELECT 1').get();
      // Simulate a v16 database: remove the new table physically.
      await seed.customStatement('DROP TABLE upi_mandates');
      await seed.customStatement(
        'INSERT INTO accounts (id, name, type, opening_balance_minor, emoji, '
        'color_value, sort_order, is_archived, is_demo, created_at) '
        "VALUES (1, 'Cash', 0, 0, 'C', 0, 0, 0, 0, 0)",
      );
      await seed.customStatement('PRAGMA user_version = 16');
      await seed.close();

      final upgraded = AppDatabase(NativeDatabase(file));
      addTearDown(() async {
        await upgraded.close();
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final tables = await upgraded
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name = 'upi_mandates'",
          )
          .get();
      expect(tables, hasLength(1));

      final cols = await upgraded
          .customSelect('PRAGMA table_info(upi_mandates)')
          .get();
      expect(
        cols.map((c) => c.data['name']).toSet(),
        containsAll([
          'id',
          'merchant',
          'amount_minor',
          'frequency',
          'anchor_date_key',
          'note',
          'is_active',
          'is_from_statement',
          'is_demo',
          'created_at',
          'updated_at',
        ]),
      );

      // Existing rows survive the upgrade.
      final row = await upgraded
          .customSelect('SELECT name FROM accounts WHERE id = 1')
          .getSingle();
      expect(row.data['name'], 'Cash');

      final version = await upgraded
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data['user_version'], 18);
    },
  );

  test(
    'v18 adds shared expense columns to bill_splits and bill_split_members',
    () async {
      final dir = await Directory.systemTemp.createTemp('amb_shared_expense_mig_');
      final file = File('${dir.path}/v17.sqlite');

      final seed = AppDatabase(NativeDatabase(file));
      await seed.customSelect('SELECT 1').get();
      // Simulate a v17 database: remove the new columns physically.
      await seed.customStatement('ALTER TABLE bill_splits DROP COLUMN owed_minor');
      await seed.customStatement('ALTER TABLE bill_splits DROP COLUMN is_settled');
      await seed.customStatement('ALTER TABLE bill_split_members DROP COLUMN net_owed_minor');
      await seed.customStatement('ALTER TABLE bill_split_members DROP COLUMN is_settled');
      await seed.customStatement('PRAGMA user_version = 17');
      await seed.close();

      final upgraded = AppDatabase(NativeDatabase(file));
      addTearDown(() async {
        await upgraded.close();
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      // Verify bill_splits has the new columns
      final splitCols = await upgraded
          .customSelect('PRAGMA table_info(bill_splits)')
          .get();
      final splitColNames = splitCols.map((c) => c.data['name'] as String).toSet();
      expect(splitColNames, contains('owed_minor'));
      expect(splitColNames, contains('is_settled'));

      // Verify bill_split_members has the new columns
      final memberCols = await upgraded
          .customSelect('PRAGMA table_info(bill_split_members)')
          .get();
      final memberColNames = memberCols.map((c) => c.data['name'] as String).toSet();
      expect(memberColNames, contains('net_owed_minor'));
      expect(memberColNames, contains('is_settled'));

      final version = await upgraded
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data['user_version'], 18);
    },
  );
}
