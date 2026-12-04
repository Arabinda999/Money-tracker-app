import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/features/onboarding/bootstrap_provider.dart';

import 'db_helper.dart';

/// Startup smoke tests.
///
/// These guard the cold-start path that previously froze the app on its splash:
/// drift opens the database on a background isolate, and any platform-channel
/// call in that isolate throws
/// `Bad state: The BackgroundIsolateBinaryMessenger.instance value is invalid`
/// and leaves the first query hanging forever.
void main() {
  test('cold start: bootstrap resolves from a fresh local DB', () async {
    final db = createTestDb();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [dbProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    final onboarded = await container
        .read(bootstrapProvider.future)
        .timeout(const Duration(seconds: 5));

    // Fresh install => no profile => onboarding. The point is that it
    // *resolves* instead of staying in loading forever.
    expect(onboarded, isFalse);
  });

  test('cold start: bootstrap sees an existing profile', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await db
        .into(db.profiles)
        .insert(
          ProfilesCompanion.insert(
            name: 'Test',
            currency: 'INR',
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );

    final container = ProviderContainer(
      overrides: [dbProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    final onboarded = await container
        .read(bootstrapProvider.future)
        .timeout(const Duration(seconds: 5));

    expect(onboarded, isTrue);
  });

  test('DB open path never touches platform channels in the drift isolate', () {
    final source = File('lib/data/db/app_database.dart').readAsStringSync();

    // flutter_secure_storage / MethodChannel require
    // BackgroundIsolateBinaryMessenger.ensureInitialized in the drift isolate,
    // which is never set up here. Reintroducing either re-creates the freeze.
    expect(
      source.contains('FlutterSecureStorage'),
      isFalse,
      reason:
          'flutter_secure_storage is a platform channel and cannot run in '
          "drift's background isolate.",
    );
    expect(
      source.contains('MethodChannel('),
      isFalse,
      reason: 'Platform channels cannot run in drift\'s background isolate.',
    );
    // SQLCipher is not bundled (sqlcipher_flutter_libs is an EOL no-op), so a
    // PRAGMA key would be a silent no-op that misleads readers into thinking
    // the database is encrypted.
    expect(source.contains('PRAGMA key'), isFalse);
  });
}
