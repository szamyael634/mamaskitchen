import 'package:flutter_test/flutter_test.dart';
import 'package:mamaskitchen/backend_metrics.dart';

void main() {
  test('nearExpiryCount counts ISO dates within window', () {
    final now = DateTime.now().toUtc();
    final isoSoon = now.add(const Duration(days: 2)).toIso8601String();
    final isoLater = now.add(const Duration(days: 10)).toIso8601String();

    final products = [
      {'id': 1, 'expiration_date': isoSoon},
      {'id': 2, 'expiration_date': isoLater},
      {'id': 3, 'expiration_date': null},
    ];

    expect(nearExpiryCount(products, 3), 1);
  });

  test('nearExpiryCount counts epoch seconds and ms', () {
    final now = DateTime.now().toUtc();
    final epochMsSoon = (now.add(const Duration(days: 1)).millisecondsSinceEpoch).toString();
    final epochMsLater = (now.add(const Duration(days: 5)).millisecondsSinceEpoch).toString();

    final products = [
      {'expiration': epochMsSoon},
      {'expiry': epochMsLater},
    ];

    expect(nearExpiryCount(products, 2), 1);
  });

  test('nearExpiryCount ignores expired products', () {
    final now = DateTime.now().toUtc();
    final past = now.subtract(const Duration(days: 1)).toIso8601String();
    final products = [
      {'expiration_date': past},
    ];
    expect(nearExpiryCount(products, 3), 0);
  });
}
