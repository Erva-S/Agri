import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/app_config.dart';
import 'l10n/app_strings.dart';
import 'models/operator_models.dart';
import 'repositories/operator_repository.dart';
import 'repositories/seeded_operator_repository.dart';
import 'repositories/supabase_operator_repository.dart';
import 'screens/earnings_screen.dart';
import 'screens/farmer_sign_in_screen.dart';
import 'screens/jobs_screen.dart';
import 'screens/operator_home_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/rental/rental_home_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/start_screen.dart';
import 'services/biometric_auth_service.dart';
import 'services/draft_store.dart';
import 'services/farmer_api_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final draftStore = DraftStore();
  final initialLang = await draftStore.loadLanguage();

  OperatorRepository repository;
  if (AppConfig.hasSupabaseConfig) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );
    repository = SupabaseOperatorRepository(Supabase.instance.client);
  } else {
    repository = SeededOperatorRepository();
  }

  runApp(
    DhartiApp(
      repository: repository,
      draftStore: draftStore,
      initialLocale: Locale(initialLang),
    ),
  );
}

enum _EntryFlow {
  start,
  farmerSignIn,
  operatorSignIn,
  farmerHome,
  operatorHome,
}

/// Root application coordinator starting on Farmer vs Operator selection
/// (or restoring a persisted Farmer/Operator session).
class DhartiApp extends StatefulWidget {
  final OperatorRepository repository;
  final DraftStore draftStore;
  final Locale initialLocale;
  final FarmerApiService? farmerApiService;
  final BiometricAuthService? biometricService;

  const DhartiApp({
    super.key,
    required this.repository,
    required this.draftStore,
    this.initialLocale = const Locale('en'),
    this.farmerApiService,
    this.biometricService,
  });

  @override
  State<DhartiApp> createState() => _DhartiAppState();
}

class _DhartiAppState extends State<DhartiApp> {
  late Locale _locale;
  _EntryFlow _flow = _EntryFlow.start;
  bool _loading = true;
  FarmerSession? _farmerSession;
  OperatorProfile? _operatorProfile;

  @override
  void initState() {
    super.initState();
    _locale = widget.initialLocale;
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      final farmer = await widget.draftStore.loadFarmerSession();
      if (farmer != null && mounted) {
        setState(() {
          _farmerSession = farmer;
          _locale = Locale(farmer.language == 'hi' ? 'hi' : 'en');
          _flow = _EntryFlow.farmerHome;
          _loading = false;
        });
        return;
      }
      final op = await widget.repository.currentOperator();
      if (op != null && mounted) {
        setState(() {
          _operatorProfile = op;
          if (op.preferredLanguage == 'en' || op.preferredLanguage == 'hi') {
            _locale = Locale(op.preferredLanguage);
          }
          _flow = _EntryFlow.operatorHome;
        });
      }
    } catch (_) {
      // Fall back to start screen.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleLanguage() async {
    final next = _locale.languageCode == 'en' ? 'hi' : 'en';
    setState(() => _locale = Locale(next));
    await widget.draftStore.saveLanguage(next);
    if (_operatorProfile != null) {
      try {
        await widget.repository.updateLanguagePreference(next);
      } catch (_) {}
    }
  }

  Future<void> _onFarmerSignedIn(FarmerSession session) async {
    await widget.draftStore.saveFarmerSession(session);
    if (!mounted) return;
    setState(() {
      _farmerSession = session;
      _locale = Locale(session.language == 'hi' ? 'hi' : 'en');
      _flow = _EntryFlow.farmerHome;
    });
  }

  Future<void> _signOutFarmer() async {
    await widget.draftStore.clearFarmerSession();
    if (!mounted) return;
    setState(() {
      _farmerSession = null;
      _flow = _EntryFlow.start;
    });
  }

  Future<void> _signOutOperator() async {
    await widget.repository.signOut();
    if (!mounted) return;
    setState(() {
      _operatorProfile = null;
      _flow = _EntryFlow.start;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dharti Rental',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: _locale,
      supportedLocales: const [Locale('en'), Locale('hi')],
      localizationsDelegates: const [
        AppStrings.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) =>
          MobileFirstShell(child: child ?? const SizedBox.shrink()),
      home: _loading
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : switch (_flow) {
              _EntryFlow.start => StartScreen(
                onSelectFarmer: () =>
                    setState(() => _flow = _EntryFlow.farmerSignIn),
                onSelectOperator: () =>
                    setState(() => _flow = _EntryFlow.operatorSignIn),
                onToggleLanguage: _toggleLanguage,
              ),
              _EntryFlow.farmerSignIn => FarmerSignInScreen(
                farmerApiService: widget.farmerApiService,
                biometricService: widget.biometricService,
                onSignedIn: _onFarmerSignedIn,
                onBack: () => setState(() => _flow = _EntryFlow.start),
                onToggleLanguage: _toggleLanguage,
              ),
              _EntryFlow.operatorSignIn => SignInScreen(
                repository: widget.repository,
                onSignedIn: (p) => setState(() {
                  _operatorProfile = p;
                  _flow = _EntryFlow.operatorHome;
                }),
                onBack: () => setState(() => _flow = _EntryFlow.start),
                onToggleLanguage: _toggleLanguage,
              ),
              _EntryFlow.farmerHome => RentalHomeScreen(
                isHindi: _locale.languageCode == 'hi',
                onToggleLanguage: _toggleLanguage,
                farmerSession: _farmerSession,
                farmerApiService: widget.farmerApiService,
                onSignOut: _signOutFarmer,
                onOpenOperatorMode: () => setState(() {
                  _flow = _operatorProfile != null
                      ? _EntryFlow.operatorHome
                      : _EntryFlow.operatorSignIn;
                }),
              ),
              _EntryFlow.operatorHome => _HomeShell(
                profile: _operatorProfile!,
                repository: widget.repository,
                draftStore: widget.draftStore,
                onToggleLanguage: _toggleLanguage,
                onSignOut: _signOutOperator,
                onExitToRental: _farmerSession != null
                    ? () => setState(() => _flow = _EntryFlow.farmerHome)
                    : null,
              ),
            },
    );
  }
}

/// Preserved entry point for existing Farmer Rental UI widget tests.
class DhartiRentalApp extends StatefulWidget {
  final OperatorRepository repository;
  final DraftStore draftStore;
  final Locale initialLocale;

  const DhartiRentalApp({
    super.key,
    required this.repository,
    required this.draftStore,
    this.initialLocale = const Locale('en'),
  });

  @override
  State<DhartiRentalApp> createState() => _DhartiRentalAppState();
}

class _DhartiRentalAppState extends State<DhartiRentalApp> {
  late Locale _locale;
  bool _operatorMode = false;

  @override
  void initState() {
    super.initState();
    _locale = widget.initialLocale;
  }

  Future<void> _toggleLanguage() async {
    final next = _locale.languageCode == 'en' ? 'hi' : 'en';
    setState(() => _locale = Locale(next));
    await widget.draftStore.saveLanguage(next);
  }

  @override
  Widget build(BuildContext context) {
    if (_operatorMode) {
      return DhartiOperatorApp(
        repository: widget.repository,
        draftStore: widget.draftStore,
        initialLocale: _locale,
        onExitToRental: () => setState(() => _operatorMode = false),
      );
    }

    return MaterialApp(
      title: 'Dharti Rental',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: _locale,
      supportedLocales: const [Locale('en'), Locale('hi')],
      localizationsDelegates: const [
        AppStrings.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) =>
          MobileFirstShell(child: child ?? const SizedBox.shrink()),
      home: RentalHomeScreen(
        isHindi: _locale.languageCode == 'hi',
        onToggleLanguage: _toggleLanguage,
        onOpenOperatorMode: () => setState(() => _operatorMode = true),
      ),
    );
  }
}

/// Preserved entry point for existing Operator Module tests.
class DhartiOperatorApp extends StatefulWidget {
  final OperatorRepository repository;
  final DraftStore draftStore;
  final Locale initialLocale;
  final VoidCallback? onExitToRental;

  const DhartiOperatorApp({
    super.key,
    required this.repository,
    required this.draftStore,
    this.initialLocale = const Locale('en'),
    this.onExitToRental,
  });

  @override
  State<DhartiOperatorApp> createState() => _DhartiOperatorAppState();
}

class _DhartiOperatorAppState extends State<DhartiOperatorApp> {
  late Locale _locale;
  OperatorProfile? _profile;
  bool _checkingSession = true;

  @override
  void initState() {
    super.initState();
    _locale = widget.initialLocale;
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      final op = await widget.repository.currentOperator();
      if (mounted) {
        setState(() {
          _profile = op;
          if (op != null &&
              (op.preferredLanguage == 'en' || op.preferredLanguage == 'hi')) {
            _locale = Locale(op.preferredLanguage);
          }
        });
      }
    } catch (_) {
      // Remain on sign-in screen if session restore fails.
    } finally {
      if (mounted) setState(() => _checkingSession = false);
    }
  }

  Future<void> _toggleLanguage() async {
    final next = _locale.languageCode == 'en' ? 'hi' : 'en';
    setState(() => _locale = Locale(next));
    await widget.draftStore.saveLanguage(next);
    if (_profile != null) {
      try {
        await widget.repository.updateLanguagePreference(next);
      } catch (_) {}
    }
  }

  Future<void> _signOut() async {
    await widget.repository.signOut();
    if (mounted) setState(() => _profile = null);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dharti Operator',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: _locale,
      supportedLocales: const [Locale('en'), Locale('hi')],
      localizationsDelegates: const [
        AppStrings.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) =>
          MobileFirstShell(child: child ?? const SizedBox.shrink()),
      home: _checkingSession
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _profile == null
          ? SignInScreen(
              repository: widget.repository,
              onSignedIn: (p) => setState(() => _profile = p),
              onToggleLanguage: _toggleLanguage,
              onBack: widget.onExitToRental,
            )
          : _HomeShell(
              profile: _profile!,
              repository: widget.repository,
              draftStore: widget.draftStore,
              onToggleLanguage: _toggleLanguage,
              onSignOut: _signOut,
              onExitToRental: widget.onExitToRental,
            ),
    );
  }
}

class _HomeShell extends StatefulWidget {
  final OperatorProfile profile;
  final OperatorRepository repository;
  final DraftStore draftStore;
  final VoidCallback onToggleLanguage;
  final VoidCallback onSignOut;
  final VoidCallback? onExitToRental;

  const _HomeShell({
    required this.profile,
    required this.repository,
    required this.draftStore,
    required this.onToggleLanguage,
    required this.onSignOut,
    this.onExitToRental,
  });

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: _index == 0 || _index == 2
          ? null
          : AppBar(
              title: Text(_index == 1 ? s.navJobs : s.navProfile),
              backgroundColor: AppTheme.primaryGreen,
              foregroundColor: Colors.white,
              leading: widget.onExitToRental != null
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: widget.onExitToRental,
                    )
                  : null,
              actions: [
                if (!widget.repository.isLiveBackend)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.accentAmber,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'DEMO',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
      body: SafeArea(
        top: _index == 0 || _index == 2,
        bottom: false,
        child: IndexedStack(
          index: _index,
          children: [
            OperatorHomeScreen(
              profile: widget.profile,
              repository: widget.repository,
              draftStore: widget.draftStore,
              onOpenJobsTab: () => setState(() => _index = 1),
            ),
            JobsScreen(
              repository: widget.repository,
              draftStore: widget.draftStore,
            ),
            const EarningsScreen(),
            ProfileScreen(
              profile: widget.profile,
              repository: widget.repository,
              onToggleLanguage: widget.onToggleLanguage,
              onSignOut: widget.onSignOut,
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(LucideIcons.house),
            selectedIcon: const Icon(
              LucideIcons.house,
              color: AppTheme.primaryGreen,
            ),
            label: s.navHome,
          ),
          NavigationDestination(
            icon: const Icon(LucideIcons.clipboardList),
            selectedIcon: const Icon(
              LucideIcons.clipboardList,
              color: AppTheme.primaryGreen,
            ),
            label: s.navJobs,
          ),
          NavigationDestination(
            icon: const Icon(LucideIcons.trendingUp),
            selectedIcon: const Icon(
              LucideIcons.trendingUp,
              color: AppTheme.primaryGreen,
            ),
            label: s.navEarnings,
          ),
          NavigationDestination(
            icon: const Icon(LucideIcons.user),
            selectedIcon: const Icon(
              LucideIcons.user,
              color: AppTheme.primaryGreen,
            ),
            label: s.navProfile,
          ),
        ],
      ),
    );
  }
}
