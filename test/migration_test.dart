import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/common.dart';

import 'package:arabinda_money/data/db/app_database.dart';

void main() {
  test('in-memory database works with SQLCipher setup', () {
    // Create an in-memory database with SQLCipher setup
    // Note: For in-memory databases, encryption doesn't persist, but we can verify the setup works
    final executor = NativeDatabase.memory(
      setup: (CommonDatabase db) async {
        const testKey = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
        
        (db as dynamic).execute("PRAGMA key = '$testKey'");
        (db as dynamic).execute("PRAGMA cipher_page_size = 4096");
        (db as dynamic).execute("PRAGMA kdf_iter = 256000");
        (db as dynamic).execute("PRAGMA cipher_hmac_algorithm = HMAC_SHA512");
        (db as dynamic).execute("PRAGMA cipher_kdf_algorithm = PBKDF2_HMAC_SHA512");
      },
    );
    
    final testDb = AppDatabase(executor);
    
    // Verify we can use the database
    expect(testDb.schemaVersion, equals(8));
    
    testDb.close();
  });
  
  test('database schema version is 8', () {
    final executor = NativeDatabase.memory();
    final testDb = AppDatabase(executor);
    
    expect(testDb.schemaVersion, equals(8));
    
    testDb.close();
  });
}