import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Raised when a `.dhanShare` file cannot be written or read. Messages are
/// user-facing and never distinguish "wrong passphrase" from "tampered file"
/// on decrypt, so a damaged file cannot be used as a passphrase oracle.
class ShareFileException implements Exception {
  final String message;
  const ShareFileException(this.message);

  @override
  String toString() => message;
}

/// Encrypted envelope for offline shared-expense files (`.dhanShare`).
///
/// Uses the same primitives as encrypted backups: PBKDF2-HMAC-SHA256 key
/// derivation with a random 16-byte salt, AES-256-GCM with a random 12-byte
/// nonce, and the envelope metadata bound as additional authenticated data.
/// No device identifiers, account ids or file paths are stored in the file.
class ShareFileCodec {
  ShareFileCodec._();

  static const String format = 'dhan-diary-shared-expense';
  static const int version = 1;
  static const String payloadFormat = 'dhan-diary-shared-expense-payload';
  static const int payloadVersion = 1;
  static const int minPassphraseLength = 8;
  static const int kdfIterations = 120000;

  static const String _kdfName = 'PBKDF2-HMAC-SHA256';
  static const String _cipherName = 'AES-256-GCM';
  static const String _aad = 'dhan-diary-shared-expense/v1';

  static const String notAFileMessage =
      'This is not a Dhan Diary shared expense file.';
  static const String damagedMessage = 'This shared expense file is damaged.';
  static const String wrongPassphraseMessage =
      'Wrong passphrase, or the shared expense file is damaged.';

  /// Encrypts [payload] with [passphrase] and returns the UTF-8 bytes of the
  /// envelope, ready to be saved as a `.dhanShare` file.
  static Future<Uint8List> encrypt(
    Map<String, dynamic> payload,
    String passphrase,
  ) async {
    if (passphrase.length < minPassphraseLength) {
      throw const ShareFileException(
        'Use a passphrase of at least $minPassphraseLength characters.',
      );
    }
    final rnd = Random.secure();
    Uint8List randomBytes(int length) =>
        Uint8List.fromList(List<int>.generate(length, (_) => rnd.nextInt(256)));

    final salt = randomBytes(16);
    final nonce = randomBytes(12);
    final key = await _deriveKey(passphrase, salt, kdfIterations);
    final clear = utf8.encode(jsonEncode(payload));
    final box = await AesGcm.with256bits().encrypt(
      clear,
      secretKey: key,
      nonce: nonce,
      aad: utf8.encode(_aad),
    );

    final envelope = <String, dynamic>{
      'format': format,
      'version': version,
      'kdf': _kdfName,
      'iterations': kdfIterations,
      'salt': base64Encode(salt),
      'cipher': _cipherName,
      'nonce': base64Encode(nonce),
      'cipherText': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  /// Parses and decrypts a `.dhanShare` file. Throws [ShareFileException] for
  /// anything other than a valid file with the right passphrase.
  static Future<Map<String, dynamic>> decrypt(
    Uint8List bytes,
    String passphrase,
  ) async {
    if (passphrase.isEmpty) {
      throw const ShareFileException('Enter the file passphrase.');
    }

    final Map<String, dynamic> envelope;
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const ShareFileException(notAFileMessage);
      }
      envelope = decoded;
    } on ShareFileException {
      rethrow;
    } catch (_) {
      throw const ShareFileException(notAFileMessage);
    }

    if (envelope['format'] != format) {
      throw const ShareFileException(notAFileMessage);
    }
    final fileVersion = envelope['version'];
    if (fileVersion is! int || fileVersion < 1) {
      throw const ShareFileException(damagedMessage);
    }
    if (fileVersion > version) {
      throw const ShareFileException(
        'This shared expense file was made by a newer version of Dhan Diary.',
      );
    }
    final kdf = envelope['kdf'];
    final cipher = envelope['cipher'];
    final iterations = envelope['iterations'];
    if (kdf is! String || cipher is! String || iterations is! int) {
      throw const ShareFileException(damagedMessage);
    }
    if (kdf != _kdfName || cipher != _cipherName) {
      throw const ShareFileException(
        'Unsupported shared expense file encryption.',
      );
    }
    if (iterations < 10000 || iterations > 2000000) {
      throw const ShareFileException(damagedMessage);
    }

    final salt = _bytesField(envelope, 'salt', 16);
    final nonce = _bytesField(envelope, 'nonce', 12);
    final cipherText = _bytesField(envelope, 'cipherText', null);
    final mac = _bytesField(envelope, 'mac', 16);

    final List<int> clear;
    try {
      final key = await _deriveKey(passphrase, salt, iterations);
      clear = await AesGcm.with256bits().decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
        aad: utf8.encode(_aad),
      );
    } catch (_) {
      throw const ShareFileException(wrongPassphraseMessage);
    }

    try {
      final decoded = jsonDecode(utf8.decode(clear));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException();
      }
      return decoded;
    } catch (_) {
      throw const ShareFileException(damagedMessage);
    }
  }

  static Uint8List _bytesField(
    Map<String, dynamic> map,
    String key,
    int? expectedLength,
  ) {
    final raw = map[key];
    if (raw is! String) {
      throw const ShareFileException(damagedMessage);
    }
    try {
      final bytes = base64Decode(raw);
      if (bytes.isEmpty) throw const FormatException();
      if (expectedLength != null && bytes.length != expectedLength) {
        throw const FormatException();
      }
      return bytes;
    } catch (_) {
      throw const ShareFileException(damagedMessage);
    }
  }

  static Future<SecretKey> _deriveKey(
    String passphrase,
    Uint8List salt,
    int iterations,
  ) {
    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    return kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }
}
