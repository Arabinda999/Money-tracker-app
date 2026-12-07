import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'sync_models.dart';

/// Storage adapter for sync blobs. The engine seals every op before handing it
/// to the backend, so a backend only ever sees ciphertext.
abstract class SyncBackend {
  Future<void> append({required String deviceId, required Uint8List blob});

  /// Reads everything appended after [offsets]. Offsets are byte positions in
  /// each device's append-only log.
  Future<SyncPull> pull({required Map<String, int> offsets});

  Future<List<SyncDeviceInfo>> devices();

  Future<void> revoke(String deviceId);

  /// Removes every sync blob this app wrote. Used by "Delete cloud data".
  Future<void> deleteAll();

  String get description;
}

const _filePrefix = 'amb-sync-device-';

Uint8List _frame(Uint8List blob) {
  final out = Uint8List(4 + blob.length);
  final view = ByteData.sublistView(out);
  view.setUint32(0, blob.length, Endian.big);
  out.setRange(4, out.length, blob);
  return out;
}

/// A sync destination that is just a directory. It can be a folder on the
/// phone, on an SD card, or a cloud folder that the OS keeps in sync (for
/// example a Google Drive folder). No account or server is required.
class FolderSyncBackend implements SyncBackend {
  final Directory directory;
  FolderSyncBackend(this.directory);

  @override
  String get description => 'Folder: ${directory.path}';

  @override
  Future<void> append({
    required String deviceId,
    required Uint8List blob,
  }) async {
    await directory.create(recursive: true);
    final file = File('${directory.path}/$_filePrefix$deviceId.log');
    final raf = await file.open(mode: FileMode.append);
    try {
      await raf.writeFrom(_frame(blob));
      await raf.flush();
    } finally {
      await raf.close();
    }
  }

  @override
  Future<SyncPull> pull({required Map<String, int> offsets}) async {
    await directory.create(recursive: true);
    final next = <String, int>{};
    final blobs = <PulledBlob>[];

    final entries = await directory.list().toList();
    for (final entity in entries.whereType<File>()) {
      final name = entity.uri.pathSegments.last;
      if (!name.startsWith(_filePrefix) || !name.endsWith('.log')) continue;
      final deviceId = name.substring(
        _filePrefix.length,
        name.length - '.log'.length,
      );
      final bytes = await entity.readAsBytes();
      var offset = offsets[deviceId] ?? 0;
      if (offset < 0 || offset > bytes.length) offset = 0;
      var pos = offset;
      while (pos + 4 <= bytes.length) {
        final length = ByteData.sublistView(
          bytes,
          pos,
          pos + 4,
        ).getUint32(0, Endian.big);
        if (length < 0 || pos + 4 + length > bytes.length) break;
        final blob = Uint8List.sublistView(bytes, pos + 4, pos + 4 + length);
        blobs.add(
          PulledBlob(deviceId: deviceId, offset: pos + 4 + length, blob: blob),
        );
        pos += 4 + length;
      }
      next[deviceId] = pos;
    }
    return SyncPull(offsets: next, blobs: blobs);
  }

  @override
  Future<List<SyncDeviceInfo>> devices() async {
    if (!await directory.exists()) return const [];
    final result = <SyncDeviceInfo>[];
    await for (final entity in directory.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (!name.startsWith(_filePrefix) || !name.endsWith('.log')) continue;
      final stat = await entity.stat();
      result.add(
        SyncDeviceInfo(
          deviceId: name.substring(
            _filePrefix.length,
            name.length - '.log'.length,
          ),
          lastSeenMs: stat.modified.millisecondsSinceEpoch,
        ),
      );
    }
    result.sort((a, b) => b.lastSeenMs.compareTo(a.lastSeenMs));
    return result;
  }

  @override
  Future<void> revoke(String deviceId) async {
    final file = File('${directory.path}/$_filePrefix$deviceId.log');
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> deleteAll() async {
    if (!await directory.exists()) return;
    await for (final entity in directory.list()) {
      final name = entity.uri.pathSegments.last;
      if (name.startsWith('amb-sync-')) {
        await entity.delete(recursive: true);
      }
    }
  }
}

/// In-memory backend used by tests and by the "preview" mode in the app.
class MemorySyncBackend implements SyncBackend {
  final Map<String, BytesBuilder> _logs = {};
  final Map<String, DateTime> _seen = {};

  @override
  String get description => 'In-memory sync';

  @override
  Future<void> append({
    required String deviceId,
    required Uint8List blob,
  }) async {
    (_logs[deviceId] ??= BytesBuilder(copy: true)).add(_frame(blob));
    _seen[deviceId] = DateTime.now();
  }

  @override
  Future<SyncPull> pull({required Map<String, int> offsets}) async {
    final next = <String, int>{};
    final out = <PulledBlob>[];
    for (final entry in _logs.entries) {
      final bytes = entry.value.toBytes();
      var offset = offsets[entry.key] ?? 0;
      if (offset < 0 || offset > bytes.length) offset = 0;
      var pos = offset;
      while (pos + 4 <= bytes.length) {
        final length = ByteData.sublistView(
          bytes,
          pos,
          pos + 4,
        ).getUint32(0, Endian.big);
        if (pos + 4 + length > bytes.length) break;
        out.add(
          PulledBlob(
            deviceId: entry.key,
            offset: pos + 4 + length,
            blob: Uint8List.sublistView(bytes, pos + 4, pos + 4 + length),
          ),
        );
        pos += 4 + length;
      }
      next[entry.key] = pos;
    }
    return SyncPull(offsets: next, blobs: out);
  }

  @override
  Future<List<SyncDeviceInfo>> devices() async {
    final list = _logs.keys
        .map(
          (id) => SyncDeviceInfo(
            deviceId: id,
            lastSeenMs: (_seen[id] ?? DateTime.now()).millisecondsSinceEpoch,
          ),
        )
        .toList();
    list.sort((a, b) => b.lastSeenMs.compareTo(a.lastSeenMs));
    return list;
  }

  @override
  Future<void> revoke(String deviceId) async {
    _logs.remove(deviceId);
    _seen.remove(deviceId);
  }

  @override
  Future<void> deleteAll() async {
    _logs.clear();
    _seen.clear();
  }
}

Map<String, int> decodeOffsets(String? json) {
  if (json == null || json.isEmpty) return {};
  try {
    final decoded = jsonDecode(json);
    if (decoded is Map) {
      return {
        for (final e in decoded.entries)
          if (e.value is int) e.key.toString(): e.value as int,
      };
    }
  } catch (_) {}
  return {};
}

String encodeOffsets(Map<String, int> offsets) => jsonEncode(offsets);
