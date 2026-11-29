import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/features/sms_capture/sms_sender.dart';

void main() {
  group('normalize', () {
    test('upper-cases and strips separators', () {
      expect(SmsSenderClassifier.normalize('ad-hdfcbk'), 'ADHDFCBK');
    });

    test('drops the +91 country code for named senders', () {
      expect(SmsSenderClassifier.normalize('+91-AD-HDFCBK'), 'ADHDFCBK');
    });

    test('keeps numeric senders intact', () {
      expect(
        SmsSenderClassifier.normalize('+91 98765 43210'),
        '919876543210',
      );
    });
  });

  group('classification', () {
    test('recognises HDFC with a route prefix', () {
      final s = SmsSenderClassifier.classify('AD-HDFCBK');
      expect(s.isVerified, isTrue);
      expect(s.bank, 'HDFC Bank');
    });

    test('recognises SBI with a route prefix', () {
      expect(
        SmsSenderClassifier.classify('VK-SBIINB').isVerified,
        isTrue,
      );
    });

    test('recognises Axis even though it starts with the AX prefix letters', () {
      expect(SmsSenderClassifier.classify('AXISBK').bank, 'Axis Bank');
    });

    test('recognises UPI app senders', () {
      expect(SmsSenderClassifier.classify('AD-PAYTMB').isVerified, isTrue);
      expect(SmsSenderClassifier.classify('PHONEPE').isVerified, isTrue);
      expect(SmsSenderClassifier.classify('GOOGLEPAY').isVerified, isTrue);
    });

    test('unknown senders are not verified', () {
      expect(SmsSenderClassifier.classify('AD-OFFER').isVerified, isFalse);
      expect(SmsSenderClassifier.classify('57575').isVerified, isFalse);
      expect(SmsSenderClassifier.classify('').isVerified, isFalse);
    });
  });
}
