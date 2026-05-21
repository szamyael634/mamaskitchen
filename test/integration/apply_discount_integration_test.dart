import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

// Integration test that uses SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY environment variables.
// It will create a product via REST, call the RPC apply_discount_rpc, and verify the product was updated.

void main() {
  final supabaseUrl = Platform.environment['SUPABASE_URL'];
  final serviceRole = Platform.environment['SUPABASE_SERVICE_ROLE_KEY'];

  if (supabaseUrl == null || serviceRole == null) {
    print('Skipping integration tests: SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY not set.');
    return;
  }

  group('apply_discount integration', () {
    test('apply_discount_rpc updates product', () async {
      // Create a temporary product
      final createRes = await http.post(
        Uri.parse('$supabaseUrl/rest/v1/products'),
        headers: {
          'apikey': serviceRole,
          'Authorization': 'Bearer $serviceRole',
          'Content-Type': 'application/json',
          'Prefer': 'return=representation',
        },
        body: jsonEncode({
          'name': 'Integration test product ${DateTime.now().millisecondsSinceEpoch}',
          'price': 100,
          'is_active': true,
        }),
      );

      expect(createRes.statusCode, 201);
      final created = jsonDecode(createRes.body) as List<dynamic>;
      final product = created.first as Map<String, dynamic>;
      final productId = product['id'];
      expect(productId, isNotNull);

      // Call RPC apply_discount_rpc using service role
      final rpcRes = await http.post(
        Uri.parse('$supabaseUrl/rpc/apply_discount_rpc'),
        headers: {
          'apikey': serviceRole,
          'Authorization': 'Bearer $serviceRole',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'in_product_id': productId,
          'in_discount_pct': 20,
          'in_discount_price': 80,
        }),
      );

      expect(rpcRes.statusCode, anyOf([200, 204]));

      // Fetch product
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
      expect(updated['discount_pct'] ?? 0, greaterThan(0));
    });
  });
}
