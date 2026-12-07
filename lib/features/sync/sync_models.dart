import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// One portable change in the sync log. `uuid` is the record identity and
/// `version` increases on every local edit, which gives last-writer-wins a
/// deterministic order without trusting wall clocks alone.
class SyncOp {
  final String opId;
  final String entity;
  final String uuid;
  final String deviceId;
  final String deviceName;
  final int version;
  final int updatedAtUs;
  final bool deleted;
  final Map<String, dynamic> payload;

  const SyncOp({
    required this.opId,
    required this.entity,
    required this.uuid,
    required this.deviceId,
    required this.deviceName,
    required this.version,
    required this.updatedAtUs,
    required this.deleted,
    required this.payload,
  });

  Map<String, dynamic> toJson() => {
    'op': opId,
    'entity': entity,
    'uuid': uuid,
    'device': deviceId,
    'deviceName': deviceName,
    'version': version,
    'updatedAtUs': updatedAtUs,
    'deleted': deleted,
    'payload': payload,
  };

  static SyncOp? fromJson(Map<String, dynamic> json) {
    final opId = json['op'];
    final entity = json['entity'];
    final uuid = json['uuid'];
    final device = json['device'];
    final version = json['version'];
    final updatedAtUs = json['updatedAtUs'];
    final deleted = json['deleted'];
    final payload = json['payload'];
    if (opId is! String ||
        entity is! String ||
        uuid is! String ||
        device is! String ||
        version is! int ||
        updatedAtUs is! int ||
        deleted is! bool ||
        payload is! Map) {
      return null;
    }
    return SyncOp(
      opId: opId,
      entity: entity,
      uuid: uuid,
      deviceId: device,
      deviceName: (json['deviceName'] as String?) ?? 'Another device',
      version: version,
      updatedAtUs: updatedAtUs,
      deleted: deleted,
      payload: Map<String, dynamic>.from(payload),
    );
  }

  /// JSON with sorted keys; used for hashes and conflict display.
  String canonicalPayload() => canonicalJson(payload);
}

/// Stable JSON encoding (sorted keys, no whitespace) for content hashes.
String canonicalJson(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => '$k').toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${canonicalJson(value[k])}').join(',')}}';
  }
  if (value is List) {
    return '[${value.map(canonicalJson).join(',')}]';
  }
  return jsonEncode(value);
}

Future<String> sha256Hex(List<int> bytes) async {
  final hash = await Sha256().hash(bytes);
  final out = StringBuffer();
  for (final b in hash.bytes) {
    out.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

Future<String> sha256Text(String text) => sha256Hex(utf8.encode(text));

class SyncPull {
  final Map<String, int> offsets;
  final List<PulledBlob> blobs;
  const SyncPull({required this.offsets, required this.blobs});
}

class PulledBlob {
  final String deviceId;
  final int offset;
  final Uint8List blob;
  const PulledBlob({
    required this.deviceId,
    required this.offset,
    required this.blob,
  });
}

class SyncDeviceInfo {
  final String deviceId;
  final String? name;
  final int lastSeenMs;
  const SyncDeviceInfo({
    required this.deviceId,
    this.name,
    required this.lastSeenMs,
  });
}
