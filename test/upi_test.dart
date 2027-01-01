import 'package:flutter_test/flutter_test.dart';
import 'package:smartpark/core/format.dart';
import 'package:smartpark/core/upi.dart';

void main() {
  group('buildUpiUri', () {
    test('builds a standard UPI link with INR', () {
      final u = buildUpiUri(upiId: 'shop@okbank', payeeName: 'City Parking', amount: 126);
      expect(u, 'upi://pay?pa=shop%40okbank&pn=City%20Parking&am=126.00&cu=INR');
    });
    test('trims input and keeps two decimals', () {
      final u = buildUpiUri(upiId: ' a.b@upi ', payeeName: ' Raj ', amount: 49.5);
      expect(u.contains('am=49.50'), isTrue);
      expect(u.contains('pn=Raj&'), isTrue);
    });
  });

  group('vUpiId', () {
    test('accepts valid ids', () {
      expect(vUpiId('name@okaxis'), isNull);
      expect(vUpiId('9876543210@ybl'), isNull);
    });
    test('rejects invalid ids', () {
      expect(vUpiId('nobank'), isNotNull);
      expect(vUpiId('a@'), isNotNull);
    });
    test('optional vs required when empty', () {
      expect(vUpiId(''), isNull);
      expect(vUpiId('', required: true), isNotNull);
    });
  });

  group('validators', () {
    test('mobile needs 10 digits', () {
      expect(vMobile('98765 43210'), isNull);
      expect(vMobile('12345'), isNotNull);
    });
    test('password min length', () {
      expect(vPassword('12345'), isNotNull);
      expect(vPassword('123456'), isNull);
    });
  });
}
