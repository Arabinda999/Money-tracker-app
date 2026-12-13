import 'dart:convert';
import 'dart:typed_data';

/// Raised when an encrypted backup's inner archive cannot be read.
class BackupArchiveException implements Exception {
  final String message;
  const BackupArchiveException(this.message);
  @override
  String toString() => message;
}

/// The plaintext container that sits inside the AES-GCM envelope of a v2
/// backup. It carries the SQLite snapshot, encrypted attachment blobs, the
/// profile avatar and a small manifest.
///
/// Layout (big-endian):
///
///   `"AMAR2\n"`                       6 bytes
///   `uint32 manifestLength`
///   `manifest JSON`                   utf8
///   repeated:
///     `uint32 nameLength`
///     `name`                          utf8
///     `uint32 dataLength`
///     `data`
///
/// Everything is length-prefixed so a corrupt file fails loudly instead of
/// reading past the end of the buffer.
class BackupArchive {
  static const _magic = 'AMAR2\n';
  static const databaseEntry = 'database.sqlite';

  final Map<String, dynamic> manifest;
  final Map<String, Uint8List> entries;

  const BackupArchive({required this.manifest, required this.entries});

  Uint8List encode() {
    final manifestBytes = utf8.encode(jsonEncode(manifest));
    final builder = BytesBuilder(copy: false)
      ..add(ascii.encode(_magic))
      ..add(_uint32(manifestBytes.length))
      ..add(manifestBytes);
    entries.forEach((name, bytes) {
      final nameBytes = utf8.encode(name);
      builder
        ..add(_uint32(nameBytes.length))
        ..add(nameBytes)
        ..add(_uint32(bytes.length))
        ..add(bytes);
    });
    return builder.takeBytes();
  }

  static BackupArchive decode(Uint8List bytes) {
    if (bytes.length < _magic.length) {
      throw const BackupArchiveException('This backup archive is incomplete.');
    }
    if (ascii.decode(bytes.sublist(0, _magic.length)) != _magic) {
      throw const BackupArchiveException('This backup archive is damaged.');
    }
    var offset = _magic.length;

    int readUint32() {
      if (offset + 4 > bytes.length) {
        throw const BackupArchiveException('This backup archive is damaged.');
      }
      final value = ByteData.sublistView(bytes).getUint32(offset, Endian.big);
      offset += 4;
      return value;
    }

    Uint8List readBytes(int length) {
      if (length < 0 || offset + length > bytes.length) {
        throw const BackupArchiveException('This backup archive is damaged.');
      }
      final slice = Uint8List.fromList(bytes.sublist(offset, offset + length));
      offset += length;
      return slice;
    }

    final manifestLength = readUint32();
    final Map<String, dynamic> manifest;
    try {
      final decoded = jsonDecode(utf8.decode(readBytes(manifestLength)));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      manifest = decoded;
    } on BackupArchiveException {
      rethrow;
    } catch (_) {
      throw const BackupArchiveException('This backup archive is damaged.');
    }

    final entries = <String, Uint8List>{};
    while (offset < bytes.length) {
      final name = utf8.decode(readBytes(readUint32()));
      final data = readBytes(readUint32());
      entries[name] = data;
    }
    if (!entries.containsKey(databaseEntry)) {
      throw const BackupArchiveException(
        'This backup does not contain a database.',
      );
    }
    return BackupArchive(manifest: manifest, entries: entries);
  }

  static Uint8List _uint32(int value) {
    final out = Uint8List(4);
    ByteData.sublistView(out).setUint32(0, value, Endian.big);
    return out;
  }
}
