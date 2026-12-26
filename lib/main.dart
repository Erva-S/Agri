import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/app_config.dart';
import 'l10n/app_strings.dart';
import 'models/operator_models.dart';
import 'repositories/operator_repository.dart';
import 'repositories/seeded_operator_repository.dart';
import 'repositories/supabase_operator_repository.dart';
import 'screens/jobs_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/rental/rental_home_screen.dart';
import 'screens/sign_in_screen.dart';
import 'services/draft_store.dart';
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
    DhartiRentalApp(
      repository: repository,
      draftStore: draftStore,
      initialLocale: Locale(initialLang),
    ),
  );
}

/// Main Dharti Rental UI (Farmer Equipment Rental + Operator Module switch).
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
      } catch (_) {
        // Local preference is already saved.
      }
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
      home: _checkingSession
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _profile == null
          ? SignInScreen(
              repository: widget.repository,
              onSignedIn: (p) => setState(() => _profile = p),
              onToggleLanguage: _toggleLanguage,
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
      appBar: AppBar(
        title: Text(_index == 0 ? s.appTitle : s.navProfile),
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
      body: IndexedStack(
        index: _index,
        children: [
          JobsScreen(
            repository: widget.repository,
            draftStore: widget.draftStore,
          ),
          ProfileScreen(
            profile: widget.profile,
            repository: widget.repository,
            onToggleLanguage: widget.onToggleLanguage,
            onSignOut: widget.onSignOut,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.work_outline),
            selectedIcon: const Icon(Icons.work),
            label: s.navJobs,
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: s.navProfile,
          ),
        ],
      ),
    );
  }
}
