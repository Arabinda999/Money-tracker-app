import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// AES-256-GCM envelope used for keep-a-copy attachments.
///
/// The key is generated once and stored in `flutter_secure_storage`, which is
/// backed by the Android Keystore (or iOS Keychain). The ciphertext is a
/// self-contained blob:
///
///   `AMB1` | 12-byte nonce | ciphertext | 16-byte GCM tag
///
/// `AMB1` makes a stray plaintext file obvious during restore validation.
class AttachmentCipher {
  final SecretKey _key;

  AttachmentCipher(List<int> keyBytes)
    : _key = SecretKey(List<int>.unmodifiable(keyBytes)) {
    if (keyBytes.length != 32) {
      throw ArgumentError('Attachment key must be 32 bytes.');
    }
  }

  static final _magic = Uint8List.fromList([0x41, 0x4D, 0x42, 0x31]);

  Future<Uint8List> encrypt(List<int> plaintext) async {
    final nonce = AttachmentCipher.randomBytes(12);
    final box = await AesGcm.with256bits().encrypt(
      plaintext,
      secretKey: _key,
      nonce: nonce,
    );
    return Uint8List.fromList([
      ..._magic,
      ...nonce,
      ...box.cipherText,
      ...box.mac.bytes,
    ]);
  }

  Future<Uint8List> decrypt(Uint8List blob) async {
    if (blob.length < 4 + 12 + 16 || !_hasMagic(blob)) {
      throw const AttachmentException('This attachment is damaged.');
    }
    final nonce = blob.sublist(4, 16);
    final cipher = blob.sublist(16, blob.length - 16);
    final tag = blob.sublist(blob.length - 16);
    try {
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(cipher, nonce: nonce, mac: Mac(tag)),
        secretKey: _key,
      );
      return Uint8List.fromList(clear);
    } catch (_) {
      throw const AttachmentException(
        'This attachment could not be opened on this device.',
      );
    }
  }

  static bool _hasMagic(Uint8List blob) {
    for (var i = 0; i < 4; i++) {
      if (blob[i] != _magic[i]) return false;
    }
    return true;
  }

  static Uint8List randomBytes(int length) {
    final rnd = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => rnd.nextInt(256)),
    );
  }
}

class AttachmentException implements Exception {
  final String message;
  const AttachmentException(this.message);
  @override
  String toString() => message;
}

/// A saved encrypted attachment. `path` is the encrypted blob, never the
/// original photo or PDF.
class StoredAttachment {
  final String path;
  final String mimeType;
  final int byteSize;
  final String fileName;

  const StoredAttachment({
    required this.path,
    required this.mimeType,
    required this.byteSize,
    required this.fileName,
  });
}

/// Where the per-device attachment key lives. Kept behind a seam so tests and
/// the backup service can run without platform channels.
abstract class AttachmentKeyStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

class SecureAttachmentKeyStore implements AttachmentKeyStore {
  final FlutterSecureStorage storage;
  const SecureAttachmentKeyStore([this.storage = const FlutterSecureStorage()]);

  @override
  Future<String?> read() =>
      storage.read(key: AttachmentStore.attachmentKeyName);

  @override
  Future<void> write(String value) =>
      storage.write(key: AttachmentStore.attachmentKeyName, value: value);

  @override
  Future<void> delete() =>
      storage.delete(key: AttachmentStore.attachmentKeyName);
}

/// Writes/reads the encrypted blobs under the app-support directory.
///
/// `keep: false` means "scan only, don't keep": the caller extracts the text
/// and never calls [store]. Nothing is written to disk in that mode.
class AttachmentStore {
  final AttachmentKeyStore keyStore;
  final Future<Directory> Function() supportDirectory;

  AttachmentStore({
    AttachmentKeyStore? keyStore,
    Future<Directory> Function()? supportDirectory,
  }) : keyStore = keyStore ?? const SecureAttachmentKeyStore(),
       supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  static const attachmentKeyName = 'doc_attachment_key_v1';

  Future<AttachmentCipher> _cipher() async {
    var stored = await keyStore.read();
    if (stored == null || stored.isEmpty) {
      final fresh = base64Encode(AttachmentCipher.randomBytes(32));
      await keyStore.write(fresh);
      stored = fresh;
    }
    return AttachmentCipher(base64Decode(stored));
  }

  /// The raw base64 key, or null if none has been created yet.
  Future<String?> exportKey() async {
    final stored = await keyStore.read();
    return (stored == null || stored.isEmpty) ? null : stored;
  }

  /// Restores a key exported by [exportKey]. A malformed key is ignored so a
  /// bad backup cannot silently break future attachments.
  Future<bool> importKey(String value) async {
    try {
      final bytes = base64Decode(value);
      if (bytes.length != 32) return false;
      await keyStore.write(value);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Directory> attachmentsDirectory() async {
    final root = await supportDirectory();
    final dir = Directory('${root.path}/attachments');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Raw ciphertext for backup. Never decrypts.
  Future<Uint8List?> readEncryptedBlob(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  /// Writes a ciphertext blob restored from a backup and returns its new path.
  Future<String> writeEncryptedBlob(String fileName, Uint8List blob) async {
    final dir = await attachmentsDirectory();
    final safe = fileName.replaceAll(RegExp(r'[\\/]'), '_');
    final file = File('${dir.path}/$safe');
    await file.writeAsBytes(blob, flush: true);
    return file.path;
  }

  Future<StoredAttachment> store(
    Uint8List bytes, {
    required String mimeType,
    required String extension,
  }) async {
    final cipher = await _cipher();
    final encrypted = await cipher.encrypt(bytes);
    final dir = await attachmentsDirectory();
    final name =
        '${DateTime.now().microsecondsSinceEpoch}-${_randomTag()}.$extension.enc';
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(encrypted, flush: true);
    return StoredAttachment(
      path: file.path,
      mimeType: mimeType,
      byteSize: bytes.length,
      fileName: name,
    );
  }

  Future<Uint8List> read(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const AttachmentException('This attachment is missing.');
    }
    final cipher = await _cipher();
    return cipher.decrypt(await file.readAsBytes());
  }

  Future<void> delete(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  /// Deletes every encrypted blob. Called by "Delete all my data".
  Future<void> deleteAll() async {
    final root = await supportDirectory();
    final dir = Directory('${root.path}/attachments');
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// Removes the per-device key. The next [store] call generates a fresh one.
  /// Called by "Delete all my data" so no ciphertext can ever be reopened.
  Future<void> clearKey() async {
    try {
      await keyStore.delete();
    } catch (_) {
      // A missing/inaccessible keychain entry is not an error here.
    }
  }

  static String _randomTag() {
    final rnd = Random.secure();
    return List<int>.generate(
      8,
      (_) => rnd.nextInt(256),
    ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

final attachmentStoreProvider = Provider<AttachmentStore>(
  (ref) => AttachmentStore(),
);
