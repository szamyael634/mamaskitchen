import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'backend_service.dart';
import 'backend_metrics.dart';

const Color _background = Color(0xFFF7F1E8);
const Color _surface = Color(0xFFFFF8F1);
const Color _textDark = Color(0xFF42352B);
const Color _textMuted = Color(0xFF6F6258);
const Color _terracotta = Color(0xFFC97A5A);
const Color _sage = Color(0xFF7D9A7A);
const Color _clay = Color(0xFFB06C3E);
const Color _stone = Color(0xFF6C5A4E);

void main() => runApp(const MamaSKitchenApp());

enum AppRole { buyer, seller, rider, admin }

enum WorkspaceTab { home, cart, orders, profile }

class MamaSKitchenApp extends StatelessWidget {
  const MamaSKitchenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MamaS Kitchen',
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Georgia',
        scaffoldBackgroundColor: _background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _terracotta,
          brightness: Brightness.light,
          surface: _surface,
        ),
        textTheme: const TextTheme(
          headlineLarge: TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: _textDark,
          ),
          headlineMedium: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: _textDark,
          ),
          titleLarge: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: _textDark,
          ),
          bodyLarge: TextStyle(fontSize: 16, height: 1.45, color: _textMuted),
          bodyMedium: TextStyle(fontSize: 14, height: 1.35, color: _textMuted),
        ),
      ),
      home: const _SessionGate(),
    );
  }
}

class _AppStateScope extends StatefulWidget {
  const _AppStateScope({required this.child});

  final Widget child;

  static _AppStateScopeState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_AppStateInherited>();
    assert(scope != null, 'App state scope not found');
    return scope!.state;
  }

  @override
  State<_AppStateScope> createState() => _AppStateScopeState();
}

class _AppStateScopeState extends State<_AppStateScope> {
  bool authenticated = false;
  AppRole role = AppRole.buyer;

  void startAs(AppRole newRole) {
    setState(() {
      role = newRole;
      authenticated = true;
    });
  }

  void signOut() => setState(() => authenticated = false);

  @override
  Widget build(BuildContext context) {
    return _AppStateInherited(state: this, child: widget.child);
  }
}

class _AppStateInherited extends InheritedWidget {
  const _AppStateInherited({required this.state, required super.child});

  final _AppStateScopeState state;

  @override
  bool updateShouldNotify(_AppStateInherited oldWidget) => oldWidget.state != state;
}

class _SessionGate extends StatefulWidget {
  const _SessionGate();

  @override
  State<_SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<_SessionGate> {
  late Future<WorkspaceSessionData> _sessionFuture = BackendService.instance.loadSessionData();

  Future<void> _refresh() async {
    setState(() {
      _sessionFuture = BackendService.instance.loadSessionData();
    });
  }

  Future<void> _handleSignIn(String email, String password) async {
    await BackendService.instance.signInWithPassword(email: email, password: password);
    await _refresh();
  }

  Future<void> _handleSignOut() async {
    await BackendService.instance.signOut();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<WorkspaceSessionData>(
      future: _sessionFuture,
      builder: (context, snapshot) {
        final session = snapshot.data;

        if (snapshot.connectionState != ConnectionState.done && session == null) {
          return const Scaffold(
            body: Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
          );
        }

        if (session == null) {
          return const _LiveOnlyStateScreen(
            title: 'Supabase unavailable',
            message: 'Could not load session data. Check your network and Supabase settings.',
          );
        }

        if (!session.isConfigured) {
          return _LiveOnlyStateScreen(
            title: 'Supabase unavailable',
            message: session.errorMessage ?? 'Configure the Supabase URL and publishable key to continue.',
          );
        }

        if (!session.isAuthenticated) {
          return _LoginScreen(onSignIn: _handleSignIn);
        }

        final role = _roleFromString(session.role);
        if (role == null) {
          return _LiveOnlyStateScreen(
            title: 'No role assigned',
            message: session.errorMessage ?? 'Add a role to the profiles table for this user.',
            actionLabel: 'Sign out',
            onAction: _handleSignOut,
          );
        }

        return _WorkspaceShell(
          key: ValueKey(session.session?.user.id ?? role),
          role: role,
          onSignOut: _handleSignOut,
        );
      },
    );
  }
}

class _LoginScreen extends StatefulWidget {
  const _LoginScreen({required this.onSignIn});

  final Future<void> Function(String email, String password) onSignIn;

  @override
  State<_LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<_LoginScreen> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  String? errorMessage;
  bool submitting = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final email = emailController.text.trim();
    // Mobile autofill and clipboard pastes can accidentally include spaces.
    final password = passwordController.text.trim();
    if (email.isEmpty || password.isEmpty) {
      setState(() => errorMessage = 'Enter your email and password.');
      return;
    }

    setState(() {
      submitting = true;
      errorMessage = null;
    });

    try {
      await widget.onSignIn(email, password);
    } on AuthException catch (error) {
      final activeHost = Uri.tryParse(BackendConfig.supabaseUrl)?.host ?? BackendConfig.supabaseUrl;
      final code = error.code?.trim();
      if (code == 'invalid_credentials') {
        setState(
          () => errorMessage =
              'Invalid email or password for $activeHost. If using seeded demo accounts, use password MamaKitchen123!.',
        );
      } else {
        setState(() => errorMessage = 'Sign in failed [$code]: ${error.message}');
      }
    } catch (error) {
      setState(() => errorMessage = 'Sign in failed: $error');
    } finally {
      if (mounted) {
        setState(() => submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_background, _surface, Color(0xFFF3E3D2)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 860;
                    final leftPane = const _HeroPanel();
                    final rightPane = Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: const Color(0xFFE6D5C6)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Sign in to continue',
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: _textDark),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Your role is loaded from the profiles table after Supabase authenticates the session.',
                            style: TextStyle(color: _textMuted),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Connected project: ${Uri.tryParse(BackendConfig.supabaseUrl)?.host ?? BackendConfig.supabaseUrl}',
                            style: const TextStyle(fontSize: 12, color: _stone),
                          ),
                          const SizedBox(height: 20),
                          TextField(
                            controller: emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(labelText: 'Email'),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: passwordController,
                            obscureText: true,
                            decoration: const InputDecoration(labelText: 'Password'),
                          ),
                          if (errorMessage != null) ...[
                            const SizedBox(height: 14),
                            Text(errorMessage!, style: const TextStyle(color: Colors.redAccent)),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: FilledButton(
                              onPressed: submitting ? null : submit,
                              child: submitting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('Sign in'),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No manual role picker is used. Workspace access comes from the authenticated Supabase profile.',
                            style: TextStyle(fontSize: 12, color: _textMuted),
                          ),
                        ],
                      ),
                    );

                    return compact
                        ? ListView(
                            children: [
                              leftPane,
                              const SizedBox(height: 16),
                              rightPane,
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 5, child: leftPane),
                              const SizedBox(width: 16),
                              Expanded(flex: 4, child: rightPane),
                            ],
                          );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveOnlyStateScreen extends StatelessWidget {
  const _LiveOnlyStateScreen({
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: const Color(0xFFE6D5C6)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: _textDark)),
                const SizedBox(height: 10),
                Text(message, style: const TextStyle(color: _textMuted, height: 1.5)),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(onPressed: onAction, child: Text(actionLabel!)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

AppRole? _roleFromString(String? value) {
  switch (value?.toLowerCase()) {
    case 'buyer':
      return AppRole.buyer;
    case 'seller':
      return AppRole.seller;
    case 'rider':
      return AppRole.rider;
    case 'admin':
      return AppRole.admin;
    default:
      return null;
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: const Color(0xFFE6D5C6)),
        boxShadow: const [
          BoxShadow(color: Color(0x1A7A4E35), blurRadius: 30, offset: Offset(0, 18)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: _terracotta,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(Icons.restaurant_menu, color: Colors.white),
              ),
              const SizedBox(width: 14),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MamaS Kitchen',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _textDark),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Warm meals. Clear roles. One shared flow.',
                    style: TextStyle(color: _textMuted),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 28),
          const Text(
            'A mobile-first kitchen marketplace that scales cleanly to web and desktop.',
            style: TextStyle(fontSize: 32, height: 1.06, fontWeight: FontWeight.w700, color: _textDark),
          ),
          const SizedBox(height: 18),
          const Text(
            'This Flutter build mirrors the demo flow with buyer, seller, rider, and admin workspaces, while changing navigation style for smaller and larger screens.',
            style: TextStyle(fontSize: 16, height: 1.5, color: _textMuted),
          ),
          const SizedBox(height: 28),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: const [
              _StatChip(label: 'Orders today', value: '128'),
              _StatChip(label: 'Kitchen partners', value: '24'),
              _StatChip(label: 'Delivery success', value: '98%'),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0E5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF0D7C5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _textDark)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, color: _textMuted)),
        ],
      ),
    );
  }
}

// Removed unused role selection and feature-grid helper widgets to reduce noise and
// resolve analyzer warnings. These were not referenced by the runtime UI.

class _WorkspaceShell extends StatefulWidget {
  const _WorkspaceShell({super.key, required this.role, required this.onSignOut});

  final AppRole role;
  final VoidCallback onSignOut;

  @override
  State<_WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<_WorkspaceShell> {
  int selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    BackendService.instance.startRealtimeListeners(
      onProductEvent: (payload) {
        // Refresh workspace data to reflect updates
        BackendService.instance.loadWorkspaceData().then((_) {
          // Trigger a rebuild by refreshing parent session gate
          // (This calls loadSessionData in the session gate when appropriate.)
        });
      },
      onExpirationLogEvent: (payload) {
        BackendService.instance.loadWorkspaceData();
      },
    );
  }

  @override
  void dispose() {
    BackendService.instance.stopRealtimeListeners();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _paletteForRole(widget.role);
    final tabs = _tabsForRole(widget.role);
    final wide = MediaQuery.sizeOf(context).width >= 980;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final useRail = wide && constraints.maxWidth >= 980;
            return Row(
              children: [
                if (useRail)
                  _DesktopRail(
                    palette: palette,
                    tabs: tabs,
                    selectedIndex: selectedIndex,
                    onSelected: (index) => setState(() => selectedIndex = index),
                    onSignOut: widget.onSignOut,
                  ),
                Expanded(
                  child: Column(
                    children: [
                      _WorkspaceHeader(palette: palette, wide: useRail, onSignOut: widget.onSignOut),
                      Expanded(
                        child: IndexedStack(
                          index: selectedIndex,
                          children: tabs.map((tab) => _WorkspacePage(role: widget.role, tab: tab)).toList(),
                        ),
                      ),
                      if (!useRail)
                        NavigationBar(
                          selectedIndex: selectedIndex,
                          onDestinationSelected: (index) => setState(() => selectedIndex = index),
                          destinations: [
                            for (final tab in tabs)
                              NavigationDestination(
                                icon: Icon(tab.icon),
                                selectedIcon: Icon(tab.selectedIcon),
                                label: tab.label,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DesktopRail extends StatelessWidget {
  const _DesktopRail({
    required this.palette,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
    required this.onSignOut,
  });

  final _RolePalette palette;
  final List<_TabSpec> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 260,
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFE6D5C6)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: palette.accent, borderRadius: BorderRadius.circular(16)),
                child: Icon(palette.icon, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(palette.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _textDark)),
                    Text(palette.subtitle, style: const TextStyle(fontSize: 12, color: _textMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ...List.generate(
            tabs.length,
            (index) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SidebarItem(
                spec: tabs[index],
                selected: index == selectedIndex,
                onTap: () => onSelected(index),
              ),
            ),
          ),
          const Spacer(),
          _RailFooter(onSignOut: onSignOut),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({required this.spec, required this.selected, required this.onTap});

  final _TabSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? spec.accent.withValues(alpha: 0.14) : Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Icon(selected ? spec.selectedIcon : spec.icon, color: selected ? spec.accent : _textMuted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  spec.label,
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? _textDark : _textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RailFooter extends StatelessWidget {
  const _RailFooter({required this.onSignOut});

  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF5E6D8),
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Today', style: TextStyle(fontWeight: FontWeight.w700, color: _textDark)),
              SizedBox(height: 6),
              Text('12 active orders\n4 riders available\n3 unresolved alerts'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onSignOut,
            icon: const Icon(Icons.swap_horiz),
            label: const Text('Switch role'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _terracotta,
              side: const BorderSide(color: _terracotta),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            ),
          ),
        ),
      ],
    );
  }
}

class _WorkspaceHeader extends StatelessWidget {
  const _WorkspaceHeader({required this.palette, required this.wide, required this.onSignOut});

  final _RolePalette palette;
  final bool wide;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.fromLTRB(wide ? 0 : 16, 16, wide ? 16 : 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0xFFE6D5C6)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: palette.accent, borderRadius: BorderRadius.circular(16)),
            child: Icon(palette.icon, color: Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(palette.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _textDark)),
                const SizedBox(height: 4),
                Text(palette.subtitle, style: const TextStyle(color: _textMuted)),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: onSignOut,
            icon: const Icon(Icons.swap_horiz),
            label: const Text('Switch role'),
          ),
        ],
      ),
    );
  }
}

class _WorkspacePage extends StatefulWidget {
  const _WorkspacePage({required this.role, required this.tab});

  final AppRole role;
  final _TabSpec tab;

  @override
  State<_WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends State<_WorkspacePage> {
  late final Future<WorkspaceBackendData> _backendFuture = BackendService.instance.loadWorkspaceData();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<WorkspaceBackendData>(
      future: _backendFuture,
      builder: (context, snapshot) {
        final backend = snapshot.data ?? WorkspaceBackendData.empty();
        if (snapshot.connectionState != ConnectionState.done && snapshot.hasData == false) {
          return const Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          );
        }

        return _WorkspaceBody(role: widget.role, tab: widget.tab, backend: backend);
      },
    );
  }
}

class _WorkspaceBody extends StatelessWidget {
  const _WorkspaceBody({required this.role, required this.tab, required this.backend});

  final AppRole role;
  final _TabSpec tab;
  final WorkspaceBackendData backend;

  @override
  Widget build(BuildContext context) {
    final palette = _paletteForRole(role);
    final copy = _copyFor(role, tab.label);
    final metrics = _liveMetricsFor(role, backend);
    final primaryItems = _liveItemsFor(role, tab.label, backend);
    final secondaryNotes = _notesFor(role);
    final actions = _actionsFor(role);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [palette.accent.withValues(alpha: 0.18), _surface]),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: const Color(0xFFE6D5C6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(tab.label.toUpperCase(), style: const TextStyle(letterSpacing: 1.2, fontSize: 12, fontWeight: FontWeight.w700)),
                    const Spacer(),
                    if (backend.isLive)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2E7),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Live backend',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF5D7859)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(copy.$1, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.1, color: _textDark)),
                const SizedBox(height: 10),
                Text(copy.$2, style: const TextStyle(fontSize: 15, height: 1.45, color: _textMuted)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (role == AppRole.admin) ...[
            _Panel(
              title: 'Backend diagnostics',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Products: ${backend.products.length}'),
                  Text('Orders: ${backend.orders.length}'),
                  Text('Profiles: ${backend.profiles.length}'),
                  Text('Notifications: ${backend.notifications.length}'),
                  Text('Cart items: ${backend.cartItems.length}'),
                  Text('Discounts: ${backend.discounts.length}'),
                  Text('Expiration logs: ${backend.expirationLogs.length}'),
                  Text('Commission records: ${backend.commissionRecords.length}'),
                  Text('Deliveries: ${backend.deliveries.length}'),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (role == AppRole.admin) ...[
            _AdminSustainabilityDashboard(products: backend.products, commissionRecords: backend.commissionRecords),
            const SizedBox(height: 16),
          ],
          if (backend.notifications.isNotEmpty) ...[
            _NotificationsPanel(notifications: backend.notifications),
            const SizedBox(height: 16),
          ],
          if (role == AppRole.buyer) ...[
            _BuyerNearExpiryDealsPanel(products: backend.products),
            const SizedBox(height: 16),
          ],
          if (role == AppRole.admin || role == AppRole.seller) ...[
            _NearExpiryPanel(products: backend.products),
            const SizedBox(height: 16),
          ],
          metrics.isEmpty
              ? const _LiveEmptyStrip(
                  title: 'No live metrics yet',
                  message: 'The backend returned no rows for this workspace section.',
                )
              : Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final metric in metrics)
                      Container(
                        width: 180,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: const Color(0xFFE6D5C6)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(metric.value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: _textDark)),
                            const SizedBox(height: 4),
                            Text(metric.label, style: const TextStyle(color: _textMuted)),
                          ],
                        ),
                      ),
                  ],
                ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 760;
              final primary = _Panel(
                title: copy.$3,
                child: primaryItems.isEmpty
                    ? const _LiveEmptyStrip(
                        title: 'No live rows',
                        message: 'This section has not returned any records from Supabase yet.',
                      )
                    : Column(
                        children: [
                          for (int i = 0; i < primaryItems.length; i++) ...[
                            _ListItemCard(item: primaryItems[i]),
                            if (i < primaryItems.length - 1) const SizedBox(height: 12),
                          ],
                        ],
                      ),
              );
              final secondary = Column(
                children: [
                  _Panel(
                    title: copy.$4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final note in secondaryNotes) ...[
                          _NoteRow(note: note),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _Panel(
                    title: 'Quick actions',
                    child: Column(
                      children: [for (final action in actions) _ActionPill(label: action)],
                    ),
                  ),
                ],
              );

              return compact
                  ? Column(children: [primary, const SizedBox(height: 16), secondary])
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: primary),
                        const SizedBox(width: 16),
                        Expanded(flex: 2, child: secondary),
                      ],
                    );
            },
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0xFFE6D5C6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: _textDark)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _ListItemCard extends StatelessWidget {
  const _ListItemCard({required this.item});

  final _ListItem item;

  @override
  Widget build(BuildContext context) {
    final isUnavailable = item.availability.toLowerCase() == 'unavailable' || item.availability.toLowerCase() == 'expired';
    return Opacity(
      opacity: isUnavailable ? 0.6 : 1.0,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: item.background,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: item.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: item.accent, borderRadius: BorderRadius.circular(16)),
              child: Icon(item.icon, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(item.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _textDark)),
                      ),
                      if (isUnavailable)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            item.availability,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.red),
                          ),
                        )
                      else
                        Text(item.trailing, style: const TextStyle(fontWeight: FontWeight.w700, color: _textDark)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(item.subtitle, style: const TextStyle(color: _textMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.fiber_manual_record, size: 10, color: _terracotta),
        const SizedBox(width: 10),
        Expanded(child: Text(note, style: const TextStyle(height: 1.4, color: _textMuted))),
      ],
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, color: _textDark)),
    );
  }
}

class _LiveEmptyStrip extends StatelessWidget {
  const _LiveEmptyStrip({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8EFE7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE6D5C6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: _textDark)),
          const SizedBox(height: 6),
          Text(message, style: const TextStyle(color: _textMuted, height: 1.4)),
        ],
      ),
    );
  }
}

class _NearExpiryPanel extends StatefulWidget {
  const _NearExpiryPanel({required this.products});

  final List<Map<String, dynamic>> products;

  @override
  State<_NearExpiryPanel> createState() => _NearExpiryPanelState();
}

class _BuyerNearExpiryDealsPanel extends StatelessWidget {
  const _BuyerNearExpiryDealsPanel({required this.products});

  final List<Map<String, dynamic>> products;

  @override
  Widget build(BuildContext context) {
    final deals = products.where((p) {
      final discount = p['discount_pct'];
      return discount != null && (discount as num) > 0;
    }).toList();

    if (deals.isEmpty) {
      return const _Panel(
        title: 'Exclusive near-expiry deals',
        child: _LiveEmptyStrip(
          title: 'No deals yet',
          message: 'Check back soon for fresh food at great prices!',
        ),
      );
    }

    return _Panel(
      title: 'Exclusive near-expiry deals',
      child: Column(
        children: [
          for (int i = 0; i < deals.length && i < 5; i++) ...[
            Builder(builder: (context) {
              final product = deals[i];
              final name = _rowText(product, const ['name', 'title', 'product_name'], 'Deal');
              final discount = (product['discount_pct'] ?? 0) as num;
              final price = _rowAmount(product, const ['price', 'amount', 'cost']);
              final discounted = price != null ? price * (1 - discount / 100) : null;
              final s = suggestedDiscount(product);
              final days = s != null ? (s['daysLeft'] is double ? (s['daysLeft'] as double).ceil() : s['daysLeft']) : '?';

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text('Expires in $days day(s)', style: const TextStyle(fontSize: 12, color: _textMuted)),
                        ],
                      ),
                    ),
                    if (price != null) ...[
                      Text(_currencyValue(price), style: const TextStyle(color: _textMuted, decoration: TextDecoration.lineThrough, fontSize: 12)),
                      const SizedBox(width: 8),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: _sage.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${discount.toInt()}% OFF\n${discounted != null ? _currencyValue(discounted) : "Save"}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: _sage),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              );
            }),
            if (i < deals.length - 1 && i < 4) const Divider(),
          ],
        ],
      ),
    );
  }
}

class _NotificationsPanel extends StatelessWidget {
  const _NotificationsPanel({required this.notifications});

  final List<Map<String, dynamic>> notifications;

  @override
  Widget build(BuildContext context) {
    if (notifications.isEmpty) {
      return const SizedBox.shrink();
    }

    return _Panel(
      title: 'Recent notifications',
      child: Column(
        children: [
          for (int i = 0; i < notifications.length && i < 3; i++) ...[
            Builder(builder: (context) {
              final notif = notifications[i];
              final title = _rowText(notif, const ['title', 'subject', 'message_title'], 'Notification');
              final message = _rowText(notif, const ['message', 'body', 'content', 'description'], 'New update');
              final type = _rowText(notif, const ['type', 'category', 'notification_type'], 'info');

              IconData icon = Icons.notifications_outlined;
              Color accent = _textMuted;
              if (type.toLowerCase().contains('discount') || type.toLowerCase().contains('deal')) {
                icon = Icons.local_offer_outlined;
                accent = _sage;
              } else if (type.toLowerCase().contains('expir') || type.toLowerCase().contains('near')) {
                icon = Icons.schedule_outlined;
                accent = _terracotta;
              } else if (type.toLowerCase().contains('order')) {
                icon = Icons.receipt_long_outlined;
                accent = _clay;
              }

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: accent, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          Text(message, style: const TextStyle(fontSize: 12, color: _textMuted), maxLines: 2, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
            if (i < notifications.length - 1 && i < 2) const Divider(),
          ],
        ],
      ),
    );
  }
}

class _AdminSustainabilityDashboard extends StatelessWidget {
  const _AdminSustainabilityDashboard({required this.products, required this.commissionRecords});

  final List<Map<String, dynamic>> products;
  final List<Map<String, dynamic>> commissionRecords;

  @override
  Widget build(BuildContext context) {
    final metrics = calculateSustainabilityMetrics(products, commissionRecords);
    final wasteReduction = metrics['wasteReductionPercentage'] as double;
    final foodSaved = metrics['estimatedFoodSaved'] as double;
    final discountedCount = metrics['discountedProductsCount'] as int;
    final savings = metrics['communitySavingsAmount'] as double;

    return _Panel(
      title: 'Sustainability & impact metrics',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${wasteReduction.toStringAsFixed(1)}%',
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: _sage),
                    ),
                    const Text('Waste reduction', style: TextStyle(color: _textMuted, fontSize: 12)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${foodSaved.toStringAsFixed(0)} units',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: _terracotta),
                    ),
                    const Text('Food saved', style: TextStyle(color: _textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(color: _textMuted.withOpacity(0.2)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$discountedCount',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: _stone),
                    ),
                    const Text('Discounted items', style: TextStyle(color: _textMuted, fontSize: 12)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _currencyValue(savings),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: _sage),
                    ),
                    const Text('Community savings', style: TextStyle(color: _textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NearExpiryPanelState extends State<_NearExpiryPanel> {
  int _daysWindow = 3;
  late List<Map<String, dynamic>> _nearList;

  @override
  void initState() {
    super.initState();
    _recompute();
  }

  void _recompute() {
    _nearList = widget.products.where((p) {
      final s = suggestedDiscount(p);
      if (s == null) return false;
      final double daysLeft = s['daysLeft'] is double ? s['daysLeft'] as double : (s['daysLeft'] as num).toDouble();
      return daysLeft <= _daysWindow;
    }).toList();
  }

  Future<void> _applyDiscount(Map<String, dynamic> product) async {
    final s = suggestedDiscount(product);
    if (s == null) return;
    final id = product['id']?.toString();
    if (id == null) return;

    setState(() => _nearList.remove(product)); // optimistic

    final success = await BackendService.instance.applyDiscountToProduct(
      productId: id,
      discountPct: s['discountPct'] as int,
      discountedPrice: s['suggestedPrice'] is double ? s['suggestedPrice'] as double : (s['suggestedPrice'] is num ? (s['suggestedPrice'] as num).toDouble() : null),
    );

    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to apply discount.')));
      setState(() => _recompute());
    }
  }

  @override
  Widget build(BuildContext context) {
    _recompute();
    if (_nearList.isEmpty) {
      return const _Panel(
        title: 'Near-expiry products',
        child: _LiveEmptyStrip(title: 'No near-expiry items', message: 'No products approaching expiration.'),
      );
    }

    // simple counts for a tiny bar chart
    final counts = <int>[0, 0, 0, 0];
    for (final p in widget.products) {
      final s = suggestedDiscount(p);
      if (s == null) continue;
      final daysLeft = s['daysLeft'] is double ? (s['daysLeft'] as double) : (s['daysLeft'] as num).toDouble();
      if (daysLeft <= 1) counts[0]++;
      else if (daysLeft <= 2) counts[1]++;
      else if (daysLeft <= 3) counts[2]++;
      else counts[3]++;
    }

    final maxCount = counts.reduce((a, b) => a > b ? a : b).clamp(1, double.infinity).toDouble();

    return _Panel(
      title: 'Near-expiry products',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Filter days:'),
              const SizedBox(width: 12),
              DropdownButton<int>(
                value: _daysWindow,
                items: const [1, 2, 3, 7].map((d) => DropdownMenuItem(value: d, child: Text('$d days'))).toList(),
                onChanged: (v) => setState(() => _daysWindow = v ?? 3),
              ),
              const Spacer(),
              Row(
                children: List.generate(4, (i) {
                  final label = i == 0 ? '<=1d' : i == 1 ? '2d' : i == 2 ? '3d' : '>3d';
                  final h = (counts[i] / (maxCount == 0 ? 1.0 : maxCount)) * 48.0;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6.0),
                    child: Column(
                      children: [
                        Container(width: 20, height: h, color: _terracotta),
                        const SizedBox(height: 6),
                        Text(label, style: const TextStyle(fontSize: 11)),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Column(
            children: [
              for (var i = 0; i < _nearList.length && i < 8; i++) ...[
                Builder(builder: (context) {
                  final row = _nearList[i];
                  final s = suggestedDiscount(row)!;
                  final title = _rowText(row, const ['name', 'title', 'product_name'], 'Product');
                  final price = s['price'] != null ? _currencyValue(s['price']) : 'Live';
                  final suggested = s['suggestedPrice'] != null ? _currencyValue(s['suggestedPrice']) : '-';
                  final days = (s['daysLeft'] is double) ? (s['daysLeft'] as double).ceil() : s['daysLeft'].toString();
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6.0),
                    child: Row(
                      children: [
                        Expanded(child: Text('$title · $days day(s)')),
                        Text(price, style: const TextStyle(color: _textMuted)),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _sage.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Text('Suggest ${s['discountPct']}% → $suggested', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          child: const Text('Apply'),
                          onPressed: () => _applyDiscount(row),
                        ),
                      ],
                    ),
                  );
                }),
                const Divider(),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _TabSpec {
  const _TabSpec({required this.label, required this.icon, required this.selectedIcon, required this.accent});

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Color accent;
}

class _RolePalette {
  const _RolePalette({required this.title, required this.subtitle, required this.accent, required this.icon, required this.background, required this.border});

  final String title;
  final String subtitle;
  final Color accent;
  final IconData icon;
  final Color background;
  final Color border;
}

class _Metric {
  const _Metric(this.value, this.label);

  final String value;
  final String label;
}

class _ListItem {
  const _ListItem({required this.title, required this.subtitle, required this.trailing, required this.icon, required this.accent, required this.background, required this.border, this.availability = 'Available'});

  final String title;
  final String subtitle;
  final String trailing;
  final IconData icon;
  final Color accent;
  final Color background;
  final Color border;
  final String availability;
}

_RolePalette _paletteForRole(AppRole role) {
  switch (role) {
    case AppRole.buyer:
      return const _RolePalette(
        title: 'Buyer Workspace',
        subtitle: 'Browse meals and place orders',
        accent: _sage,
        icon: Icons.shopping_bag_outlined,
        background: Color(0xFFEAF2E7),
        border: Color(0xFFD3E0CE),
      );
    case AppRole.seller:
      return const _RolePalette(
        title: 'Seller Workspace',
        subtitle: 'Manage menu and incoming orders',
        accent: _terracotta,
        icon: Icons.storefront_outlined,
        background: Color(0xFFF9E9E1),
        border: Color(0xFFF0D6C8),
      );
    case AppRole.rider:
      return const _RolePalette(
        title: 'Rider Workspace',
        subtitle: 'Stay on top of deliveries',
        accent: _clay,
        icon: Icons.delivery_dining_outlined,
        background: Color(0xFFF5E4D6),
        border: Color(0xFFE7CDB7),
      );
    case AppRole.admin:
      return const _RolePalette(
        title: 'Admin Workspace',
        subtitle: 'Review the full platform',
        accent: _stone,
        icon: Icons.admin_panel_settings_outlined,
        background: Color(0xFFEFE7E0),
        border: Color(0xFFDCCFC5),
      );
  }
}

List<_TabSpec> _tabsForRole(AppRole role) {
  switch (role) {
    case AppRole.buyer:
      return const [
        _TabSpec(label: 'Home', icon: Icons.home_outlined, selectedIcon: Icons.home_rounded, accent: _sage),
        _TabSpec(label: 'Cart', icon: Icons.shopping_cart_outlined, selectedIcon: Icons.shopping_cart_rounded, accent: _sage),
        _TabSpec(label: 'Orders', icon: Icons.receipt_long_outlined, selectedIcon: Icons.receipt_long_rounded, accent: _sage),
        _TabSpec(label: 'Profile', icon: Icons.person_outline, selectedIcon: Icons.person_rounded, accent: _sage),
      ];
    case AppRole.seller:
      return const [
        _TabSpec(label: 'Dashboard', icon: Icons.dashboard_outlined, selectedIcon: Icons.dashboard_rounded, accent: _terracotta),
        _TabSpec(label: 'Products', icon: Icons.fastfood_outlined, selectedIcon: Icons.fastfood_rounded, accent: _terracotta),
        _TabSpec(label: 'Orders', icon: Icons.assignment_outlined, selectedIcon: Icons.assignment_rounded, accent: _terracotta),
        _TabSpec(label: 'Profile', icon: Icons.person_outline, selectedIcon: Icons.person_rounded, accent: _terracotta),
      ];
    case AppRole.rider:
      return const [
        _TabSpec(label: 'Dashboard', icon: Icons.route_outlined, selectedIcon: Icons.route_rounded, accent: _clay),
        _TabSpec(label: 'Deliveries', icon: Icons.delivery_dining_outlined, selectedIcon: Icons.delivery_dining_rounded, accent: _clay),
        _TabSpec(label: 'Earnings', icon: Icons.payments_outlined, selectedIcon: Icons.payments_rounded, accent: _clay),
        _TabSpec(label: 'Profile', icon: Icons.person_outline, selectedIcon: Icons.person_rounded, accent: _clay),
      ];
    case AppRole.admin:
      return const [
        _TabSpec(label: 'Dashboard', icon: Icons.analytics_outlined, selectedIcon: Icons.analytics_rounded, accent: _stone),
        _TabSpec(label: 'Users', icon: Icons.groups_outlined, selectedIcon: Icons.groups_rounded, accent: _stone),
        _TabSpec(label: 'Orders', icon: Icons.checklist_outlined, selectedIcon: Icons.checklist_rounded, accent: _stone),
        _TabSpec(label: 'Profile', icon: Icons.person_outline, selectedIcon: Icons.person_rounded, accent: _stone),
      ];
  }
}

List<_Metric> _liveMetricsFor(AppRole role, WorkspaceBackendData backend) {
  switch (role) {
    case AppRole.buyer:
      if (backend.products.isEmpty && backend.orders.isEmpty && backend.cartItems.isEmpty && backend.notifications.isEmpty) {
        return const [];
      }
      return [
        _Metric('${backend.products.length}', 'Live meals'),
        _Metric('${backend.cartItems.length}', 'Cart items'),
        _Metric('${_openOrderCount(backend.orders)}', 'Open orders'),
      ];
    case AppRole.seller:
      if (backend.products.isEmpty && backend.orders.isEmpty) {
        return const [];
      }
      return [
        _Metric('${backend.products.length}', 'Live products'),
        _Metric('${_openOrderCount(backend.orders)}', 'Orders waiting'),
        _Metric(_currencyValue(_sumField(backend.orders, const ['total', 'amount', 'price'])), 'Revenue'),
      ];
    case AppRole.rider:
      if (backend.orders.isEmpty) {
        return const [];
      }
      return [
        _Metric('${_activeDeliveryCount(backend.orders)}', 'Open deliveries'),
        _Metric('${_completedOrderCount(backend.orders)}', 'Completed today'),
        _Metric(_currencyValue(_sumField(backend.orders, const ['delivery_fee', 'fee', 'earnings'])), 'Earnings'),
      ];
    case AppRole.admin:
        if (backend.profiles.isEmpty && backend.orders.isEmpty && backend.notifications.isEmpty) {
        return const [];
      }
        return [
          _Metric('${backend.profiles.length}', 'Registered users'),
          _Metric('${backend.orders.length}', 'Orders today'),
          _Metric('${backend.notifications.length}', 'Alerts to review'),
          _Metric('${nearExpiryCount(backend.products, 3)}', 'Near expiry (3d)'),
          _Metric('${backend.discounts.length}', 'Active discounts'),
        ];
  }
}

  // backend metrics helpers moved to `lib/backend_metrics.dart`.

(String, String, String, String) _copyFor(AppRole role, String tab) {
  switch (role) {
    case AppRole.buyer:
      return switch (tab) {
        'Home' => ('Discover warm meals from nearby kitchens.', 'Featured dishes and fast access to checkout.', 'Featured meals', 'Buyer notes'),
        'Cart' => ('Review your cart and confirm the order.', 'A clean order summary keeps totals visible before payment.', 'Cart items', 'Buyer notes'),
        'Orders' => ('Track where your food is right now.', 'The order feed keeps active and completed orders together.', 'Recent orders', 'Buyer notes'),
        _ => ('Keep your profile and delivery details up to date.', 'Store addresses, preferences, and notification settings.', 'Account details', 'Buyer notes'),
      };
    case AppRole.seller:
      return switch (tab) {
        'Dashboard' => ('Run the kitchen with live demand visibility.', 'Sales, stock pressure, and queue demand are visible at a glance.', 'Today\'s performance', 'Seller notes'),
        'Products' => ('Edit dishes and keep the menu fresh.', 'Product cards show stock and pricing without leaving the page.', 'Catalog items', 'Seller notes'),
        'Orders' => ('Prioritize what needs cooking next.', 'Incoming orders are grouped by urgency and prep state.', 'Incoming orders', 'Seller notes'),
        _ => ('Keep business info and payouts in sync.', 'Use the profile area for hours, bank details, and contact info.', 'Kitchen settings', 'Seller notes'),
      };
    case AppRole.rider:
      return switch (tab) {
        'Dashboard' => ('See what to pick up and where to go next.', 'Route load, active jobs, and availability stay visible.', 'Active queue', 'Rider notes'),
        'Deliveries' => ('Handle active trips in one queue.', 'Pickup and dropoff steps stay visible while moving.', 'Delivery cards', 'Rider notes'),
        'Earnings' => ('Track payouts and delivery count.', 'Completed deliveries and incentives are summarized clearly.', 'Earnings summary', 'Rider notes'),
        _ => ('Keep your rider profile and vehicle info ready.', 'Update vehicle details and contact preferences in one place.', 'Rider profile', 'Rider notes'),
      };
    case AppRole.admin:
      return switch (tab) {
        'Dashboard' => ('Monitor the whole platform from one view.', 'Live metrics, alerts, and recent events create a control-room layout.', 'Platform health', 'Admin notes'),
        'Users' => ('Inspect member activity and account health.', 'User records are grouped by role so moderation stays clear.', 'User management', 'Admin notes'),
        'Orders' => ('Watch platform throughput and exceptions.', 'Operational order tracking helps identify bottlenecks quickly.', 'Order operations', 'Admin notes'),
        _ => ('Maintain the admin profile and access scope.', 'Keep staff contact and security settings visible.', 'Admin profile', 'Admin notes'),
      };
  }
}

List<_ListItem> _liveItemsFor(AppRole role, String tab, WorkspaceBackendData backend) {
  switch (role) {
    case AppRole.buyer:
      return switch (tab) {
        'Home' => _itemsFromProducts(backend.products),
        'Cart' => _itemsFromCart(backend.cartItems.isNotEmpty ? backend.cartItems : backend.orders),
        'Orders' => _itemsFromOrders(backend.orders),
        _ => _itemsFromProfiles(backend.profiles, backend.notifications),
      };
    case AppRole.seller:
      return switch (tab) {
        'Dashboard' => _itemsFromOrders(backend.orders.isNotEmpty ? backend.orders : backend.products),
        'Products' => _itemsFromProducts(backend.products),
        'Orders' => _itemsFromOrders(backend.orders),
        _ => _itemsFromProfiles(backend.profiles, backend.notifications),
      };
    case AppRole.rider:
      return switch (tab) {
        'Dashboard' => _itemsFromOrders(backend.orders),
        'Deliveries' => _itemsFromOrders(backend.orders),
        'Earnings' => _itemsFromEarnings(backend.orders),
        _ => _itemsFromProfiles(backend.profiles, backend.notifications),
      };
    case AppRole.admin:
      return switch (tab) {
        'Dashboard' => _itemsFromAdminOverview(backend),
        'Users' => _itemsFromProfiles(backend.profiles, backend.notifications),
        'Orders' => _itemsFromOrders(backend.orders),
        _ => _itemsFromProfiles(backend.profiles, backend.notifications),
      };
  }
}


List<_ListItem> _itemsFromProducts(List<Map<String, dynamic>> rows) {
  if (rows.isEmpty) {
    return const [];
  }

  return rows.take(6).map((row) {
    final title = _rowText(row, const ['name', 'title', 'product_name'], 'Live product');
    final seller = _rowText(row, const ['seller_name', 'kitchen_name', 'merchant_name', 'owner_name'], 'Kitchen');
    final category = _rowText(row, const ['category', 'type'], 'menu item');
    final description = _rowText(row, const ['description', 'summary', 'details'], 'Pulled from Supabase');
    final price = _rowAmount(row, const ['price', 'amount', 'cost']);
    final suggestion = suggestedDiscount(row);
    
    // Check if product is expired
    final expiryDate = parseBackendDate(row['expiration_date'] ?? row['expires_at'] ?? row['expiry'] ?? row['expiration']);
    final isExpired = expiryDate != null && expiryDate.isBefore(DateTime.now().toUtc());
    final isInactive = (row['is_active'] ?? true) == false;
    final availability = (isExpired || isInactive) ? 'Unavailable' : 'Available';

    String subtitle = '$seller · $category · $description';
    if (suggestion != null) {
      final daysLeft = suggestion['daysLeft'] is double ? (suggestion['daysLeft'] as double).ceil() : suggestion['daysLeft'].toString();
      subtitle = '$subtitle · $daysLeft day(s) left';
    }
    final trailingPrice = suggestion != null && suggestion['suggestedPrice'] != null
        ? '${_currencyValue(suggestion['suggestedPrice'])} (sale)'
        : (price == null ? 'Live' : _currencyValue(price));

    return _ListItem(
      title: title,
      subtitle: subtitle,
      trailing: trailingPrice,
      icon: Icons.restaurant_menu_outlined,
      accent: _terracotta,
      background: const Color(0xFFFFF5EE),
      border: const Color(0xFFF3D7C8),
      availability: availability,
    );
  }).toList();
}

List<_ListItem> _itemsFromCart(List<Map<String, dynamic>> rows) {
  if (rows.isEmpty) {
    return const [];
  }

  return rows.take(6).map((row) {
    final title = _rowText(row, const ['product_name', 'name', 'title', 'item_name'], 'Cart item');
    final quantity = _rowText(row, const ['quantity', 'qty'], '1');
    final status = _rowText(row, const ['status'], 'Pending');
    final amount = _rowAmount(row, const ['total', 'amount', 'price']);

    return _ListItem(
      title: title,
      subtitle: 'Qty $quantity · $status',
      trailing: amount == null ? 'Open' : _currencyValue(amount),
      icon: Icons.shopping_cart_outlined,
      accent: _sage,
      background: const Color(0xFFF2F8EE),
      border: const Color(0xFFDCE7D8),
    );
  }).toList();
}

List<_ListItem> _itemsFromOrders(List<Map<String, dynamic>> rows) {
  if (rows.isEmpty) {
    return const [];
  }

  return rows.take(6).map((row) {
    final identifier = _rowText(row, const ['order_no', 'order_number', 'id'], 'Order');
    final status = _rowText(row, const ['status'], 'Pending');
    final customer = _rowText(row, const ['customer_name', 'buyer_name', 'user_name'], 'Customer');
    final amount = _rowAmount(row, const ['total', 'amount', 'price']);
    final eta = _rowText(row, const ['eta', 'estimated_time', 'delivery_eta'], '');

    return _ListItem(
      title: 'Order #$identifier',
      subtitle: eta.isEmpty ? '$customer · $status' : '$customer · $status · $eta',
      trailing: amount == null ? status : _currencyValue(amount),
      icon: _iconForStatus(status),
      accent: _clay,
      background: const Color(0xFFF8EEE3),
      border: const Color(0xFFEBCDAF),
    );
  }).toList();
}

List<_ListItem> _itemsFromEarnings(List<Map<String, dynamic>> rows) {
  if (rows.isEmpty) {
    return const [];
  }

  final total = _sumField(rows, const ['delivery_fee', 'fee', 'earnings', 'total', 'amount']);
  final completed = _completedOrderCount(rows);

  return [
    _ListItem(
      title: 'Completed deliveries',
      subtitle: '$completed jobs closed today',
      trailing: _currencyValue(total),
      icon: Icons.payments_outlined,
      accent: _terracotta,
      background: const Color(0xFFFFF5EE),
      border: const Color(0xFFF3D7C8),
    ),
    _ListItem(
      title: 'Delivery queue',
      subtitle: '${_activeDeliveryCount(rows)} open deliveries remaining',
      trailing: 'Live',
      icon: Icons.local_fire_department_outlined,
      accent: _clay,
      background: const Color(0xFFF8EEE3),
      border: const Color(0xFFEBCDAF),
    ),
  ];
}

List<_ListItem> _itemsFromProfiles(
  List<Map<String, dynamic>> profiles,
  List<Map<String, dynamic>> notifications,
) {
  if (profiles.isEmpty && notifications.isEmpty) {
    return const [];
  }

  final rows = profiles.isNotEmpty ? profiles : notifications;
  return rows.take(6).map((row) {
    final title = _rowText(row, const ['display_name', 'full_name', 'name', 'username'], 'User');
    final role = _rowText(row, const ['role', 'user_type'], 'Profile');
    final contact = _rowText(row, const ['email', 'phone', 'status'], 'Live record');

    return _ListItem(
      title: title,
      subtitle: '$role · $contact',
      trailing: profiles.isNotEmpty ? 'Account' : 'Alert',
      icon: profiles.isNotEmpty ? Icons.person_outline : Icons.notifications_outlined,
      accent: _sage,
      background: const Color(0xFFF2F8EE),
      border: const Color(0xFFDCE7D8),
    );
  }).toList();
}

List<_ListItem> _itemsFromAdminOverview(WorkspaceBackendData backend) {
  if (backend.profiles.isEmpty && backend.orders.isEmpty && backend.notifications.isEmpty) {
    return const [];
  }

  return [
    _ListItem(
      title: 'Users online',
      subtitle: '${backend.profiles.length} live user records loaded',
      trailing: 'Live',
      icon: Icons.groups_outlined,
      accent: _sage,
      background: const Color(0xFFF2F8EE),
      border: const Color(0xFFDCE7D8),
    ),
    _ListItem(
      title: 'Orders monitored',
      subtitle: '${backend.orders.length} order rows available',
      trailing: 'Live',
      icon: Icons.checklist_outlined,
      accent: _terracotta,
      background: const Color(0xFFFFF5EE),
      border: const Color(0xFFF3D7C8),
    ),
  ];
}

String _rowText(Map<String, dynamic> row, List<String> keys, String fallback) {
  for (final key in keys) {
    final value = row[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString();
    }
  }
  return fallback;
}

double? _rowAmount(Map<String, dynamic> row, List<String> keys) {
  for (final key in keys) {
    final value = row[key];
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      final parsed = double.tryParse(value.replaceAll(',', ''));
      if (parsed != null) {
        return parsed;
      }
    }
  }
  return null;
}

double _sumField(List<Map<String, dynamic>> rows, List<String> keys) {
  var total = 0.0;
  for (final row in rows) {
    final amount = _rowAmount(row, keys);
    if (amount != null) {
      total += amount;
    }
  }
  return total;
}

int _openOrderCount(List<Map<String, dynamic>> rows) {
  return rows.where((row) {
    final status = _rowText(row, const ['status'], '').toLowerCase();
    return status.isEmpty || !(status.contains('deliver') || status.contains('done') || status.contains('complete'));
  }).length;
}

int _completedOrderCount(List<Map<String, dynamic>> rows) {
  return rows.where((row) {
    final status = _rowText(row, const ['status'], '').toLowerCase();
    return status.contains('deliver') || status.contains('done') || status.contains('complete') || status.contains('paid');
  }).length;
}

int _activeDeliveryCount(List<Map<String, dynamic>> rows) {
  return rows.where((row) {
    final status = _rowText(row, const ['status'], '').toLowerCase();
    return status.isEmpty || status.contains('prep') || status.contains('ship') || status.contains('active') || status.contains('ready');
  }).length;
}

String _currencyValue(num value) {
  if (value % 1 == 0) {
    return '₱${value.toStringAsFixed(0)}';
  }
  return '₱${value.toStringAsFixed(2)}';
}

IconData _iconForStatus(String status) {
  final normalized = status.toLowerCase();
  if (normalized.contains('deliver') || normalized.contains('ship') || normalized.contains('route')) {
    return Icons.local_shipping_outlined;
  }
  if (normalized.contains('done') || normalized.contains('complete') || normalized.contains('paid')) {
    return Icons.check_circle_outline;
  }
  if (normalized.contains('prep') || normalized.contains('cook')) {
    return Icons.kitchen_outlined;
  }
  if (normalized.contains('alert') || normalized.contains('warn') || normalized.contains('issue')) {
    return Icons.warning_amber_outlined;
  }
  return Icons.receipt_long_outlined;
}

List<String> _notesFor(AppRole role) {
  switch (role) {
    case AppRole.buyer:
      return const ['Browse by category or kitchen name.', 'Tap a card to open a product detail view.', 'Checkout keeps totals visible before payment.'];
    case AppRole.seller:
      return const ['Highlight a dish when stock is healthy.', 'Pause products directly from the list.', 'Orders stay grouped by prep status.'];
    case AppRole.rider:
      return const ['Open jobs are listed by nearest pickup time.', 'Earnings can be scanned without leaving the queue.', 'Availability controls whether the rider is active.'];
    case AppRole.admin:
      return const ['Use the dashboard for triage and daily monitoring.', 'Keep unresolved alerts visible until handled.', 'The right panel is for quick review, not deep settings.'];
  }
}

List<String> _actionsFor(AppRole role) {
  switch (role) {
    case AppRole.buyer:
      return const ['Explore menu', 'Check cart', 'Track delivery'];
    case AppRole.seller:
      return const ['Add product', 'Review orders', 'Update hours'];
    case AppRole.rider:
      return const ['Go online', 'Open map', 'Mark delivered'];
    case AppRole.admin:
      return const ['Review alerts', 'Check users', 'Export report'];
  }
}
