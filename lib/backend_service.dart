import 'package:supabase_flutter/supabase_flutter.dart';

class BackendConfig {
  static const String supabaseUrl = bool.hasEnvironment('SUPABASE_URL')
      ? String.fromEnvironment('SUPABASE_URL')
      : (bool.hasEnvironment('SUPABASE_PROJECT_URL')
            ? String.fromEnvironment('SUPABASE_PROJECT_URL')
            : 'https://mdygbnkfvbdvjhqoqgqe.supabase.co');
  static const String supabaseKey = bool.hasEnvironment('SUPABASE_PUBLISHABLE_KEY')
      ? String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY')
      : (bool.hasEnvironment('SUPABASE_ANON_KEY')
            ? String.fromEnvironment('SUPABASE_ANON_KEY')
            : 'sb_publishable_XXacun0sfDwDf3t_z7sg8A_jW4aHw__');

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}

class WorkspaceBackendData {
  const WorkspaceBackendData({
    required this.products,
    required this.orders,
    required this.profiles,
    required this.notifications,
    required this.cartItems,
    required this.discounts,
    required this.expirationLogs,
    required this.commissionRecords,
    required this.deliveries,
    required this.isLive,
  });

  factory WorkspaceBackendData.empty() => const WorkspaceBackendData(
        products: [],
        orders: [],
        profiles: [],
        notifications: [],
        cartItems: [],
        discounts: [],
        expirationLogs: [],
        commissionRecords: [],
        deliveries: [],
        isLive: false,
      );

  final List<Map<String, dynamic>> products;
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> profiles;
  final List<Map<String, dynamic>> notifications;
  final List<Map<String, dynamic>> cartItems;
  final List<Map<String, dynamic>> discounts;
  final List<Map<String, dynamic>> expirationLogs;
  final List<Map<String, dynamic>> commissionRecords;
  final List<Map<String, dynamic>> deliveries;
  final bool isLive;
}

class WorkspaceSessionData {
  const WorkspaceSessionData({
    required this.session,
    required this.profile,
    required this.role,
    required this.displayName,
    required this.isAuthenticated,
    required this.isConfigured,
    required this.errorMessage,
  });

  factory WorkspaceSessionData.unconfigured() => const WorkspaceSessionData(
        session: null,
        profile: null,
        role: null,
        displayName: null,
        isAuthenticated: false,
        isConfigured: false,
        errorMessage: 'Supabase is not configured.',
      );

  factory WorkspaceSessionData.unauthenticated() => const WorkspaceSessionData(
        session: null,
        profile: null,
        role: null,
        displayName: null,
        isAuthenticated: false,
        isConfigured: true,
        errorMessage: null,
      );

  final Session? session;
  final Map<String, dynamic>? profile;
  final String? role;
  final String? displayName;
  final bool isAuthenticated;
  final bool isConfigured;
  final String? errorMessage;
}

class BackendService {
  BackendService._();

  static final BackendService instance = BackendService._();

  // Realtime subscription refs (use dynamic to avoid SDK type drift)
  dynamic _productsSub;
  dynamic _expirationLogsSub;

  Future<WorkspaceSessionData> loadSessionData() async {
    if (!BackendConfig.isSupabaseConfigured) {
      return WorkspaceSessionData.unconfigured();
    }

    final auth = Supabase.instance.client.auth;
    final session = auth.currentSession;
    if (session == null) {
      return WorkspaceSessionData.unauthenticated();
    }

    final profile = await fetchProfile(session.user.id);
    final role = _readRole(profile, session.user);
    final displayName = _readText(
      profile,
      const ['display_name', 'full_name', 'name', 'username'],
      _readUserDisplayName(session.user),
    );

    return WorkspaceSessionData(
      session: session,
      profile: profile,
      role: role,
      displayName: displayName,
      isAuthenticated: true,
      isConfigured: true,
      errorMessage: role == null ? 'No role is assigned to this account yet.' : null,
    );
  }

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) {
    return Supabase.instance.client.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  Future<void> signOut() => Supabase.instance.client.auth.signOut();

  Future<Map<String, dynamic>?> fetchProfile(String userId) async {
    if (!BackendConfig.isSupabaseConfigured) {
      return null;
    }

    final client = Supabase.instance.client;
    final possibleIdColumns = ['id', 'user_id', 'auth_user_id'];

    for (final column in possibleIdColumns) {
      try {
        final response = await client
            .from('profiles')
            .select()
            .eq(column, userId)
            .maybeSingle();
        if (response != null) {
          return Map<String, dynamic>.from(response as Map);
        }
      } catch (_) {
        // Try the next probable key.
      }
    }

    return null;
  }

  Future<WorkspaceBackendData> loadWorkspaceData() async {
    if (!BackendConfig.isSupabaseConfigured) {
      return WorkspaceBackendData.empty();
    }

    try {
      final results = await Future.wait([
        fetchRows('products'),
        fetchRows('orders'),
        fetchRows('profiles'),
        fetchRows('notifications'),
        fetchRows('cart_items'),
        fetchRows('discounts'),
        fetchRows('expiration_logs'),
        fetchRows('commission_records'),
        fetchRows('deliveries'),
      ]);

      return WorkspaceBackendData(
        products: results[0],
        orders: results[1],
        profiles: results[2],
        notifications: results[3],
        cartItems: results[4],
        discounts: results[5],
        expirationLogs: results[6],
        commissionRecords: results[7],
        deliveries: results[8],
        isLive: true,
      );
    } catch (_) {
      return WorkspaceBackendData.empty();
    }
  }

  /// Start realtime listeners for products and expiration_logs. Callbacks
  /// are invoked when an event is received; the callback should handle UI refresh.
  void startRealtimeListeners({
    required void Function(Map<String, dynamic> payload) onProductEvent,
    required void Function(Map<String, dynamic> payload) onExpirationLogEvent,
  }) {
    // Avoid duplicating subscriptions
    stopRealtimeListeners();

    _productsSub = Supabase.instance.client
        .from('products')
        .on(SupabaseEventTypes.insert, (payload) {
          final dyn = payload as dynamic;
          onProductEvent(dyn.newRecord ?? {});
        })
        .on(SupabaseEventTypes.update, (payload) {
          final dyn = payload as dynamic;
          onProductEvent(dyn.newRecord ?? {});
        })
        .on(SupabaseEventTypes.delete, (payload) {
          final dyn = payload as dynamic;
          onProductEvent(dyn.oldRecord ?? {});
        })
        .subscribe();

    _expirationLogsSub = Supabase.instance.client
        .from('expiration_logs')
        .on(SupabaseEventTypes.insert, (payload) {
          final dyn = payload as dynamic;
          onExpirationLogEvent(dyn.newRecord ?? {});
        })
        .subscribe();
  }

  void stopRealtimeListeners() {
    if (_productsSub != null) {
      Supabase.instance.client.removeSubscription(_productsSub!);
      _productsSub = null;
    }
    if (_expirationLogsSub != null) {
      Supabase.instance.client.removeSubscription(_expirationLogsSub!);
      _expirationLogsSub = null;
    }
  }

  /// Apply a discount to a product row. This updates the product's discount
  /// percentage and optional discounted price. Returns true on success.
  Future<bool> applyDiscountToProduct({
    required String productId,
    required int discountPct,
    double? discountedPrice,
  }) async {
    if (!BackendConfig.isSupabaseConfigured) return false;

    try {
      final Map<String, dynamic> update = {
        'discount_pct': discountPct,
      };
      if (discountedPrice != null) update['discount_price'] = discountedPrice;

      await Supabase.instance.client
          .from('products')
          .update(update)
          .eq('id', productId);

      return true;
    } catch (e) {
      // ignore: avoid_print
      print('applyDiscountToProduct failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchRows(
    String tableName, {
    String orderBy = 'created_at',
    int limit = 25,
  }) async {
    if (!BackendConfig.isSupabaseConfigured) {
      return const [];
    }

    try {
      try {
        final response = await Supabase.instance.client
            .from(tableName)
            .select()
            .order(orderBy, ascending: false)
            .limit(limit);

        final rows = response as List<dynamic>;
        return rows
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
      } catch (e) {
        // Some schemas may not have the expected ordering column (e.g. created_at).
        // Retry without ordering to avoid 4xx errors from PostgREST.
        try {
          final response = await Supabase.instance.client
              .from(tableName)
              .select()
              .limit(limit);

          final rows = response as List<dynamic>;
          return rows
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList();
        } catch (e2) {
          // If this fails, log and return empty list.
          // Avoid throwing so the app can continue to render gracefully.
          // Debug output helps diagnose missing tables or permission errors.
          // ignore: avoid_print
          print('BackendService.fetchRows failed for $tableName: $e2');
          return const [];
        }
      }
    } catch (_) {
      return const [];
    }
  }

  String? _readRole(Map<String, dynamic>? profile, User user) {
    final profileRole = _readText(profile, const ['role', 'user_role', 'account_role'], null);
    if (profileRole != null && profileRole.isNotEmpty) {
      return profileRole;
    }

    final metadataRole = user.appMetadata['role'] ?? user.userMetadata?['role'];
    if (metadataRole is String && metadataRole.isNotEmpty) {
      return metadataRole;
    }

    return null;
  }

  String _readUserDisplayName(User user) {
    final userMetadataName = user.userMetadata?['display_name'];
    if (userMetadataName is String && userMetadataName.trim().isNotEmpty) {
      return userMetadataName;
    }

    final appMetadataName = user.appMetadata['display_name'];
    if (appMetadataName is String && appMetadataName.trim().isNotEmpty) {
      return appMetadataName;
    }

    return user.email ?? 'Signed in user';
  }

  String? _readText(
    Map<String, dynamic>? row,
    List<String> keys,
    String? fallback,
  ) {
    if (row == null) {
      return fallback;
    }

    for (final key in keys) {
      final value = row[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }

    return fallback;
  }
}