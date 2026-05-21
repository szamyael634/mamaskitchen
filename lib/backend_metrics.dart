// Small helpers for backend-derived metrics used across the app.

DateTime? parseBackendDate(dynamic value) {
  if (value == null) return null;
  final s = value.toString().trim();
  if (s.isEmpty) return null;
  // Try ISO8601 first
  final iso = DateTime.tryParse(s);
  if (iso != null) return iso.toUtc();

  // Try epoch seconds or milliseconds
  try {
    final n = int.parse(s);
    if (n > 1000000000000) {
      return DateTime.fromMillisecondsSinceEpoch(n).toUtc();
    } else {
      return DateTime.fromMillisecondsSinceEpoch(n * 1000).toUtc();
    }
  } catch (_) {
    return null;
  }
}

int nearExpiryCount(List<Map<String, dynamic>> products, int days) {
  if (products.isEmpty) return 0;
  final now = DateTime.now().toUtc();
  var count = 0;
  for (final p in products) {
    final dynamic v = p['expiration_date'] ?? p['expires_at'] ?? p['expiry'] ?? p['expiration'];
    final dt = parseBackendDate(v);
    if (dt == null) continue;
    final diff = dt.difference(now);
    final maxHours = days * 24;
    if (diff.inHours >= 0 && diff.inHours <= maxHours) count++;
  }
  return count;
}

Map<String, dynamic>? suggestedDiscount(Map<String, dynamic> product) {
  final dt = parseBackendDate(product['expiration_date'] ?? product['expires_at'] ?? product['expiry'] ?? product['expiration']);
  if (dt == null) return null;
  final now = DateTime.now().toUtc();
  final diff = dt.difference(now);
  if (diff.inHours < 0) return null; // already expired

  final daysLeft = (diff.inHours / 24.0);
  int discountPct = 0;
  double commission = 0.10; // standard commission 10%

  if (daysLeft <= 1) {
    discountPct = 30; // flash sale
    commission = 0.02;
  } else if (daysLeft <= 2) {
    discountPct = 25;
    commission = 0.05;
  } else if (daysLeft <= 3) {
    discountPct = 15;
    commission = 0.05;
  } else {
    return null;
  }

  // parse price
  double? price;
  for (final k in ['price', 'amount', 'cost', 'total']) {
    final v = product[k];
    if (v == null) continue;
    try {
      price = double.parse(v.toString());
      break;
    } catch (_) {}
  }

  final suggestedPrice = price != null ? (price * (1 - discountPct / 100)) : null;

  return {
    'discountPct': discountPct,
    'commission': commission,
    'daysLeft': daysLeft,
    'price': price,
    'suggestedPrice': suggestedPrice,
  };
}
