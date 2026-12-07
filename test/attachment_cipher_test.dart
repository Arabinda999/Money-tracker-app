import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/features/doc_import/attachment_store.dart';

void main() {
  Uint8List key(int fill) => Uint8List.fromList(List.filled(32, fill));

  test('AES-GCM attachment round-trips byte for byte', () async {
    final cipher = AttachmentCipher(key(7));
    final plain = Uint8List.fromList(
      List<int>.generate(4096, (i) => (i * 31) % 256),
    );
    final blob = await cipher.encrypt(plain);
    expect(blob.sublist(0, 4), [0x41, 0x4D, 0x42, 0x31]);
    expect(blob.length, 4 + 12 + plain.length + 16);
    expect(blob.sublist(16, 16 + plain.length), isNot(plain));
    expect(await cipher.decrypt(blob), plain);
  });

  test('tampering with the ciphertext or tag is detected', () async {
    final cipher = AttachmentCipher(key(3));
    final blob = await cipher.encrypt(Uint8List.fromList([1, 2, 3, 4]));

    final flipped = Uint8List.fromList(blob);
    flipped[20] ^= 0xFF;
    expect(() => cipher.decrypt(flipped), throwsA(isA<AttachmentException>()));

    final badTag = Uint8List.fromList(blob);
    badTag[badTag.length - 1] ^= 0xFF;
    expect(() => cipher.decrypt(badTag), throwsA(isA<AttachmentException>()));
  });

  test('a different key cannot open the blob', () async {
    final blob = await AttachmentCipher(
      key(1),
    ).encrypt(Uint8List.fromList(List.filled(64, 9)));
    expect(
      () => AttachmentCipher(key(2)).decrypt(blob),
      throwsA(isA<AttachmentException>()),
    );
  });

  test('malformed or truncated blobs are rejected before decryption', () async {
    final cipher = AttachmentCipher(key(5));
    expect(
      () => cipher.decrypt(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<AttachmentException>()),
    );
    final blob = await cipher.encrypt(Uint8List.fromList([1, 2, 3]));
    expect(
      () => cipher.decrypt(Uint8List.sublistView(blob, 0, 20)),
      throwsA(isA<AttachmentException>()),
    );
  });

  test('a key must be exactly 32 bytes', () {
    expect(() => AttachmentCipher(List.filled(16, 1)), throwsArgumentError);
    expect(() => AttachmentCipher(List.filled(33, 1)), throwsArgumentError);
  });
}
