import 'dart:math';
import 'dart:typed_data';

/// UUIDv7 (RFC 9562): 48-bit Unix-ms timestamp, version 7, IETF variant.
/// Time-ordered ids make append-only sync logs naturally sorted.
class Uuid7 {
  static final Random _random = Random.secure();
  static int _lastMs = 0;
  static int _sequence = 0;

  static String next([DateTime? now]) {
    final bytes = Uint8List(16);
    var ms = (now ?? DateTime.now()).millisecondsSinceEpoch;
    // Keep ids strictly increasing even if the clock stalls or goes back.
    if (ms <= _lastMs) {
      _sequence++;
      if (_sequence > 0xFFF) {
        _sequence = 0;
        _lastMs++;
      }
      ms = _lastMs;
    } else {
      _lastMs = ms;
      _sequence = 0;
    }

    for (var i = 5; i >= 0; i--) {
      bytes[i] = ms & 0xFF;
      ms >>= 8;
    }
    // rand_a (12 bits) carries a monotonic counter.
    bytes[6] = 0x70 | ((_sequence >> 8) & 0x0F);
    bytes[7] = _sequence & 0xFF;
    // rand_b (62 bits).
    for (var i = 8; i < 16; i++) {
      bytes[i] = _random.nextInt(256);
    }
    bytes[8] = (bytes[8] & 0x3F) | 0x80; // variant 10xxxxxx

    final hex = StringBuffer();
    for (final b in bytes) {
      hex.write(b.toRadixString(16).padLeft(2, '0'));
    }
    final h = hex.toString();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  static bool isValid(String value) => RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-'
    r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  ).hasMatch(value);
}
