import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:arabinda_money/features/sync/sync_crypto.dart';

void main() {
  test('vault creation and unlock with passphrase', () async {
    final data = await SyncVault.create('mySecretPass123!');
    expect(data.recoveryPhrase.split(' '), hasLength(24));

    final json = data.vault.toJson();
    final unlocked = await SyncVault.unlock(json, passphrase: 'mySecretPass123!');
    expect(unlocked.dataKey, equals(data.vault.dataKey));
  });

  test('vault unlock fails with wrong passphrase', () async {
    final data = await SyncVault.create('mySecretPass123!');
    final json = data.vault.toJson();
    expect(
      () => SyncVault.unlock(json, passphrase: 'wrongPassword!'),
      throwsA(isA<SyncCryptoException>()),
    );
  });

  test('vault unlock with recovery phrase', () async {
    final data = await SyncVault.create('mySecretPass123!');
    final json = data.vault.toJson();

    final unlocked = await SyncVault.unlock(json, recoveryPhrase: data.recoveryPhrase);
    expect(unlocked.dataKey, equals(data.vault.dataKey));
  });

  test('payload encryption and decryption round-trip', () async {
    final data = await SyncVault.create('testPassphrase123');
    final plaintext = '{"amount": 1000, "note": "chai and samosa"}';
    final plainBytes = Uint8List.fromList(utf8.encode(plaintext));
    
    final sealed = await data.vault.seal(plainBytes, aad: 'test_aad');
    final opened = await data.vault.open(sealed, aad: 'test_aad');

    expect(utf8.decode(opened), equals(plaintext));
  });

  test('payload decryption fails on tampered ciphertext', () async {
    final data = await SyncVault.create('testPassphrase123');
    final plaintext = '{"amount": 1000}';
    final plainBytes = Uint8List.fromList(utf8.encode(plaintext));
    
    final sealed = await data.vault.seal(plainBytes, aad: 'test_aad');
    final tampered = Uint8List.fromList(sealed);
    tampered[tampered.length - 1] ^= 0xFF;

    expect(
      () => data.vault.open(tampered, aad: 'test_aad'),
      throwsA(isA<SyncCryptoException>()),
    );
  });

  test('change passphrase preserves data key', () async {
    final data = await SyncVault.create('oldPassphrase123');
    final updatedVault = await data.vault.changePassphrase('oldPassphrase123', 'newPassphrase456!');

    expect(updatedVault.dataKey, equals(data.vault.dataKey));

    final json = updatedVault.toJson();
    final unlocked = await SyncVault.unlock(json, passphrase: 'newPassphrase456!');
    expect(unlocked.dataKey, equals(data.vault.dataKey));
  });
}
