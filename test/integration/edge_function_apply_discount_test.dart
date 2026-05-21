import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  final functionUrl = Platform.environment['SUPABASE_FUNCTION_URL'];
  final supabaseUrl = Platform.environment['SUPABASE_URL'];
  final serviceRole = Platform.environment['SUPABASE_SERVICE_ROLE_KEY'];
  final sellerJwt = Platform.environment['TEST_SELLER_JWT'];

  if (functionUrl == null || supabaseUrl == null || serviceRole == null || sellerJwt == null) {
    print('Skipping Edge Function integration test: missing SUPABASE_FUNCTION_URL, SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY or TEST_SELLER_JWT');
    return;
  }

  group('Edge Function apply discount', () {
    test('apply via edge function and verify update', () async {
      // Create a product with service role
      final createRes = await http.post(
        Uri.parse('$supabaseUrl/rest/v1/products'),
        headers: {
          'apikey': serviceRole,
          'Authorization': 'Bearer $serviceRole',
          'Content-Type': 'application/json',
          'Prefer': 'return=representation',
        },
        body: jsonEncode({
          'name': 'EdgeFn product ${DateTime.now().millisecondsSinceEpoch}',
          'price': 120,
          'is_active': true,
        }),
      );

      expect(createRes.statusCode, 201);
      final created = jsonDecode(createRes.body) as List<dynamic>;
      final product = created.first as Map<String, dynamic>;
      final productId = product['id'];
      expect(productId, isNotNull);

      // Call Edge Function with seller JWT
      final fnRes = await http.post(
        Uri.parse(functionUrl),
        headers: {
          'Authorization': 'Bearer $sellerJwt',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'product_id': productId,
          'discount_pct': 25,
          'discount_price': 90,
        }),
      );

      expect(fnRes.statusCode, anyOf([200, 201, 204]));

      // Verify via service role
      final fetchRes = await http.get(
        Uri.parse('$supabaseUrl/rest/v1/products?id=eq.$productId'),
        headers: {
          'apikey': serviceRole,
          'Authorization': 'Bearer $serviceRole',
        },
      );

      expect(fetchRes.statusCode, 200);
      final rows = jsonDecode(fetchRes.body) as List<dynamic>;
      final updated = rows.first as Map<String, dynamic>;
      expect((updated['discount_pct'] ?? 0) > 0, isTrue);
    }, timeout: Timeout(Duration(minutes: 2)));
  });
}
