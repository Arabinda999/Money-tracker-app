import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'recovery_phrase.dart';

/// Raised for a wrong passphrase, a damaged vault, or a tampered blob. The
/// message never distinguishes "wrong key" from "tampered" on purpose.
class SyncCryptoException implements Exception {
  final String message;
  const SyncCryptoException(this.message);
  @override
  String toString() => message;
}

class SyncKdfParams {
  final int memory; // KiB
  final int iterations;
  final int parallelism;
  final int hashLength;

  const SyncKdfParams({
    this.memory = 19456, // 19 MiB, OWASP Argon2id minimum
    this.iterations = 2,
    this.parallelism = 1,
    this.hashLength = 32,
  });

  Map<String, dynamic> toJson() => {
    'name': 'Argon2id',
    'memory': memory,
    'iterations': iterations,
    'parallelism': parallelism,
    'hashLength': hashLength,
  };

  static SyncKdfParams parse(Map<String, dynamic> map) {
    if (map['name'] != 'Argon2id') {
      throw const SyncCryptoException('Unsupported key derivation.');
    }
    final memory = map['memory'];
    final iterations = map['iterations'];
    final parallelism = map['parallelism'];
    final hashLength = map['hashLength'];
    if (memory is! int ||
        iterations is! int ||
        parallelism is! int ||
        hashLength is! int ||
        memory < 8 ||
        memory > 262144 ||
        iterations < 1 ||
        iterations > 10 ||
        parallelism < 1 ||
        parallelism > 8 ||
        hashLength != 32) {
      throw const SyncCryptoException('This sync vault is damaged.');
    }
    return SyncKdfParams(
      memory: memory,
      iterations: iterations,
      parallelism: parallelism,
      hashLength: hashLength,
    );
  }
}

/// A created vault plus the one-time recovery phrase.
class SyncVaultData {
  final SyncVault vault;
  final String recoveryPhrase;
  const SyncVaultData({required this.vault, required this.recoveryPhrase});
}

/// Envelope-encrypts app data under a random 32-byte data key. The data key is
/// wrapped by Argon2id-derived keys for the passphrase and for the 24-word
/// recovery phrase, so changing the passphrase never re-encrypts any data and
/// the recovery phrase can restore everything after a reinstall.
class SyncVault {
  static const format = 'arabinda-sync-vault';
  static const version = 1;
  static const blobMagic = 'AMS1';
  static const _passAad = 'arabinda-sync-vault/v1/passphrase';
  static const _recoveryAad = 'arabinda-sync-vault/v1/recovery';
  static const _blobAadPrefix = 'arabinda-sync-blob/v1/';

  final Uint8List dataKey;
  final Map<String, dynamic> _json;
  final SyncKdfParams params;

  SyncVault._(this.dataKey, this._json, this.params);

  /// Creates a vault from a passphrase. The caller must show the recovery
  /// phrase to the user before discarding this object.
  static Future<SyncVaultData> create(
    String passphrase, {
    SyncKdfParams params = const SyncKdfParams(),
    Random? random,
  }) async {
    _validatePassphrase(passphrase);
    final rnd = random ?? Random.secure();
    final dataKey = _randomBytes(32, rnd);
    final phrase = generateRecoveryPhrase(rnd);

    final passSlot = await _wrap(passphrase, dataKey, _passAad, params, rnd);
    final recoverySlot = await _wrap(
      normaliseRecoveryPhrase(phrase),
      dataKey,
      _recoveryAad,
      params,
      rnd,
    );

    final json = <String, dynamic>{
      'format': format,
      'version': version,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'kdf': params.toJson(),
      'passphrase': passSlot,
      'recovery': recoverySlot,
    };
    return SyncVaultData(
      vault: SyncVault._(dataKey, json, params),
      recoveryPhrase: phrase,
    );
  }

  /// Restores a vault from its JSON using either the passphrase or the
  /// 24-word recovery key.
  static Future<SyncVault> unlock(
    String vaultJson, {
    String? passphrase,
    String? recoveryPhrase,
  }) async {
    final Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(vaultJson);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      json = decoded;
    } catch (_) {
      throw const SyncCryptoException('This sync vault is damaged.');
    }
    if (json['format'] != format) {
      throw const SyncCryptoException('This is not a Dhan Diary sync vault.');
    }
    final v = json['version'];
    if (v is! int || v < 1) {
      throw const SyncCryptoException('This sync vault is damaged.');
    }
    if (v > version) {
      throw const SyncCryptoException(
        'This sync vault was made by a newer app version.',
      );
    }
    final Map<String, dynamic> kdfJson;
    try {
      kdfJson = json['kdf'] as Map<String, dynamic>;
    } catch (_) {
      throw const SyncCryptoException('This sync vault is damaged.');
    }
    final params = SyncKdfParams.parse(kdfJson);

    final structured = passphrase != null && passphrase.isNotEmpty;
    final phrase = recoveryPhrase == null
        ? null
        : normaliseRecoveryPhrase(recoveryPhrase);
    final usingRecovery = phrase != null && phrase.isNotEmpty;
    if (!structured && !usingRecovery) {
      throw const SyncCryptoException('Enter your passphrase or recovery key.');
    }

    final slotName = usingRecovery ? 'recovery' : 'passphrase';
    final secret = usingRecovery ? phrase : passphrase!;
    final aad = usingRecovery ? _recoveryAad : _passAad;
    final slot = json[slotName];
    if (slot is! Map<String, dynamic>) {
      throw const SyncCryptoException('This sync vault is damaged.');
    }

    final Uint8List key;
    try {
      key = await _unwrap(secret, slot, aad, params);
      if (key.length != 32) throw const FormatException();
    } catch (_) {
      throw const SyncCryptoException(
        'Wrong passphrase or recovery key, or the vault is damaged.',
      );
    }
    return SyncVault._(key, json, params);
  }

  /// Re-wraps the same data key with a new passphrase. Encrypted data and the
  /// recovery phrase stay valid.
  Future<SyncVault> changePassphrase(
    String currentPassphrase,
    String newPassphrase,
  ) async {
    _validatePassphrase(newPassphrase);
    // Verify the current passphrase against the existing slot.
    final existing = _json['passphrase'] as Map<String, dynamic>;
    final check = await _unwrap(currentPassphrase, existing, _passAad, params);
    if (!_constantTimeEquals(check, dataKey)) {
      throw const SyncCryptoException('The current passphrase is incorrect.');
    }

    final slot = await _wrap(
      newPassphrase,
      dataKey,
      _passAad,
      params,
      Random.secure(),
    );
    final copy = Map<String, dynamic>.from(_json);
    copy['passphrase'] = slot;
    copy['updatedAt'] = DateTime.now().toUtc().toIso8601String();
    return SyncVault._(dataKey, copy, params);
  }

  /// Re-attaches a vault to a data key already held in the Android Keystore
  /// cache (after process restart). The JSON is still validated.
  static SyncVault fromStoredKey(String vaultJson, Uint8List dataKey) {
    if (dataKey.length != 32) {
      throw const SyncCryptoException('The cached sync key is damaged.');
    }
    final Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(vaultJson);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      json = decoded;
    } catch (_) {
      throw const SyncCryptoException('This sync vault is damaged.');
    }
    if (json['format'] != format ||
        (json['version'] as int?) != version ||
        json['kdf'] is! Map) {
      throw const SyncCryptoException('This sync vault is damaged.');
    }
    final params = SyncKdfParams.parse(
      Map<String, dynamic>.from(json['kdf'] as Map),
    );
    return SyncVault._(dataKey, json, params);
  }

  /// Replaces the recovery phrase with a fresh 24-word key (the old phrase
  /// stops working immediately).
  Future<SyncVault> replaceRecoveryPhrase(String phrase) async {
    final normalised = normaliseRecoveryPhrase(phrase);
    if (!looksLikeRecoveryPhrase(normalised)) {
      throw const SyncCryptoException('Use a valid 24-word recovery key.');
    }
    final slot = await _wrap(
      normalised,
      dataKey,
      _recoveryAad,
      params,
      Random.secure(),
    );
    final copy = Map<String, dynamic>.from(_json);
    copy['recovery'] = slot;
    copy['updatedAt'] = DateTime.now().toUtc().toIso8601String();
    return SyncVault._(dataKey, copy, params);
  }

  /// Encrypts a single item (a snapshot, a sync op, an export) with the data
  /// key. The AAD binds the blob to its purpose so it cannot be swapped with
  /// another encrypted file.
  Future<Uint8List> seal(Uint8List plain, {required String aad}) async {
    final nonce = _randomBytes(12, Random.secure());
    final box = await AesGcm.with256bits().encrypt(
      plain,
      secretKey: SecretKey(dataKey),
      nonce: nonce,
      aad: utf8.encode('$_blobAadPrefix$aad'),
    );
    return Uint8List.fromList([
      ...ascii.encode(blobMagic),
      ...nonce,
      ...box.cipherText,
      ...box.mac.bytes,
    ]);
  }

  Future<Uint8List> open(Uint8List blob, {required String aad}) async {
    if (blob.length < 4 + 12 + 16) {
      throw const SyncCryptoException('This encrypted file is incomplete.');
    }
    if (ascii.decode(blob.sublist(0, 4)) != blobMagic) {
      throw const SyncCryptoException('This is not an encrypted sync file.');
    }
    final nonce = blob.sublist(4, 16);
    final cipher = blob.sublist(16, blob.length - 16);
    final tag = blob.sublist(blob.length - 16);
    try {
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(cipher, nonce: nonce, mac: Mac(tag)),
        secretKey: SecretKey(dataKey),
        aad: utf8.encode('$_blobAadPrefix$aad'),
      );
      return Uint8List.fromList(clear);
    } catch (_) {
      throw const SyncCryptoException(
        'This encrypted file is damaged or belongs to another vault.',
      );
    }
  }

  /// The vault file is safe to store next to the encrypted data: it contains
  /// only salts, nonces and wrapped keys.
  String toJson() => jsonEncode(_json);

  String get createdAt =>
      _json['createdAt'] as String? ?? DateTime.now().toUtc().toIso8601String();

  // ---------------------------------------------------------------------------

  static Future<Map<String, dynamic>> _wrap(
    String secret,
    Uint8List dataKey,
    String aad,
    SyncKdfParams params,
    Random rnd,
  ) async {
    final salt = _randomBytes(16, rnd);
    final nonce = _randomBytes(12, rnd);
    final kek = await deriveKek(secret, salt, params);
    final box = await AesGcm.with256bits().encrypt(
      dataKey,
      secretKey: kek,
      nonce: nonce,
      aad: utf8.encode(aad),
    );
    return {
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'cipher': base64Encode(box.cipherText),
      'tag': base64Encode(box.mac.bytes),
    };
  }

  static Future<Uint8List> _unwrap(
    String secret,
    Map<String, dynamic> slot,
    String aad,
    SyncKdfParams params,
  ) async {
    try {
      final salt = base64Decode(slot['salt'] as String);
      final nonce = base64Decode(slot['nonce'] as String);
      final cipher = base64Decode(slot['cipher'] as String);
      final tag = base64Decode(slot['tag'] as String);
      if (salt.length != 16 || nonce.length != 12 || tag.length != 16) {
        throw const FormatException();
      }
      final kek = await deriveKek(secret, salt, params);
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(cipher, nonce: nonce, mac: Mac(tag)),
        secretKey: kek,
        aad: utf8.encode(aad),
      );
      return Uint8List.fromList(clear);
    } catch (_) {
      throw const SyncCryptoException('unable to open key slot');
    }
  }

  /// Argon2id with the vault's parameters. Public so the KDF vector test and
  /// future importers can use the exact same derivation.
  static Future<SecretKey> deriveKek(
    String secret,
    List<int> salt,
    SyncKdfParams params,
  ) {
    final kdf = Argon2id(
      memory: params.memory,
      iterations: params.iterations,
      parallelism: params.parallelism,
      hashLength: params.hashLength,
    );
    return kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(secret)),
      nonce: salt,
    );
  }

  static void _validatePassphrase(String passphrase) {
    if (passphrase.length < 8) {
      throw const SyncCryptoException(
        'Use a passphrase of at least 8 characters.',
      );
    }
    if (passphrase.length > 256) {
      throw const SyncCryptoException('Use a passphrase under 256 characters.');
    }
  }

  static Uint8List _randomBytes(int length, Random rnd) =>
      Uint8List.fromList(List<int>.generate(length, (_) => rnd.nextInt(256)));

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
