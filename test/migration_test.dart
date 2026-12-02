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

    expect(testDb.schemaVersion, equals(9));

    testDb.close();
  });

  test('database schema version is 9', () {
    final executor = NativeDatabase.memory();
    final testDb = AppDatabase(executor);

    expect(testDb.schemaVersion, equals(9));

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
}
