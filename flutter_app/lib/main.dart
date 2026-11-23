import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'src/rust/frb_generated.dart';
import 'src/rust/api/mekanzeka.dart' as mekan;
import 'features/ai_providers/data/ai_provider_service.dart';
import 'features/ai_providers/presentation/ai_settings_screen.dart';
import 'features/auth/domain/auth_state.dart';
import 'features/auth/presentation/auth_providers.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/github/data/github_service.dart';
import 'ui/design/mekan_theme.dart';
import 'application/application.dart';
import 'state/app_state.dart';
import 'application/providers.dart';
import 'ui/shell/mekan_workbench.dart';
import 'ui/shell/accessibility_scope.dart';
import 'application/service_scope.dart';
import 'l10n/app_localizations.dart';
import 'core/app_log.dart';
import 'core/logging/sentry_bootstrap.dart';

/// Production home is always [MekanWorkbench].

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Structured logging + Flutter/platform error hooks (console + memory buffer).
  AppLog.install();
  AppLog.setTag('app', 'mekanzeka');
  AppLog.setTag('mode', kReleaseMode ? 'release' : 'debug');

  // Optional: flutter run/build --dart-define=SENTRY_DSN=https://...
  await bootstrapSentry();

  String? initError;
  MekanApplication? app;

  try {
    // 1. FRB bridge — DO NOT REMOVE
    await RustLib.init();

    // 2. DB path
    final docDir = await getApplicationDocumentsDirectory();
    final dbPath = '${docDir.path}/mekanzeka.db';

    // 3. Rust runtime — DO NOT REMOVE
    // Android süreci activity kapansa da canlı kalabilir; Rust statik durumu
    // da öyle. Dart tarafı yeniden başlarken runtime zaten hazırsa tekrar
    // başlatma ("Runtime zaten başlatılmış" hatasını önler).
    if (!await mekan.isRuntimeReady()) {
      await mekan.initializeRuntime(
        dbPath: dbPath,
        workerCount: 2,
      );
    }

    // 4. Rehydrate AI providers into Rust router — DO NOT REMOVE
    await AiProviderService.rehydrateFromStorage();

    // 4b. GitHub bağlantısı (token yalnız Rust belleğinde yaşar) — hata açılışı engellemez
    await GithubService.rehydrate();

    // 5. Application composition (Workbench state/commands/services)
    app = MekanApplication();
    AppLog.breadcrumb('workspace.init');
    await app.initializeWorkspace();
    AppLog.breadcrumb('workspace.restoreLayout');
    await app.restoreLayout();
    AppLog.breadcrumb('agent.restoreSessions');
    await app.restoreAgentSessions();
  } catch (e, stack) {
    initError = '$e\n\n$stack';
    AppLog.error('MekanZeka init failed', e, stack);
  }

  final errorMessage = initError;
  final application = app;
  runApp(
    ProviderScope(
      overrides: [
        if (application != null)
          applicationProvider.overrideWithValue(application),
      ],
      child: errorMessage != null
          ? _ErrorApp(error: errorMessage)
          : MekanZekaApp(application: app),
    ),
  );
}

class MekanZekaApp extends StatefulWidget {
  const MekanZekaApp({super.key, this.application});

  final MekanApplication? application;

  @override
  State<MekanZekaApp> createState() => _MekanZekaAppState();
}

class _MekanZekaAppState extends State<MekanZekaApp> {
  static ThemeMode _resolveThemeMode(String? mode) {
    switch (mode) {
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      case 'light':
      default:
        return ThemeMode.light;
    }
  }

  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    widget.application?.addListener(_onAppState);
    WidgetsBinding.instance.addPostFrameCallback((_) => _showStartupNotices());
  }

  /// Açılışta yüklenemeyen AI sağlayıcıları sessizce kalmasın.
  void _showStartupNotices() {
    if (!mounted || AiProviderService.lastRehydrateErrors.isEmpty) return;
    final count = AiProviderService.lastRehydrateErrors.length;
    final messengerCtx = _messengerKey.currentContext;
    final l10n = messengerCtx != null
        ? Localizations.of<AppLocalizations>(messengerCtx, AppLocalizations)
        : null;
    _messengerKey.currentState?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 10),
        content: Text(
          l10n?.aiProvidersLoadFailed(count) ??
              '$count AI provider(s) could not be loaded.',
        ),
        action: SnackBarAction(
          label: l10n?.goToSettings ?? 'Settings',
          onPressed: () => _navigatorKey.currentState?.push(
            MaterialPageRoute<void>(builder: (_) => const AiSettingsScreen()),
          ),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(covariant MekanZekaApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.application != widget.application) {
      oldWidget.application?.removeListener(_onAppState);
      widget.application?.addListener(_onAppState);
    }
  }

  @override
  void dispose() {
    widget.application?.removeListener(_onAppState);
    super.dispose();
  }

  void _onAppState(AppState _) {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.application;
    final mode = _resolveThemeMode(app?.state.workbench.themeMode);
    return _materialApp(mode, app);
  }

  Widget _materialApp(ThemeMode themeMode, MekanApplication? application) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      theme: buildMekanTheme(brightness: Brightness.light),
      darkTheme: buildMekanTheme(brightness: Brightness.dark),
      themeMode: themeMode,
      // Varsayılan dil İngilizce; Ayarlar → Dil ile değiştirilir (WorkbenchLayoutState.locale).
      locale: Locale(application?.state.workbench.effectiveLocale ?? 'en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) {
        Widget tree = AccessibilityHost(child: child ?? const SizedBox.shrink());
        if (application != null) {
          tree = ServiceScope(services: application.services, child: tree);
        }
        return tree;
      },
      home: application != null
          ? _AuthGate(application: application)
          : const _ErrorApp(error: 'MekanApplication failed to start.'),
    );
  }
}

/// Session restore → LoginScreen or Workbench.
class _AuthGate extends ConsumerWidget {
  const _AuthGate({required this.application});

  final MekanApplication application;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);

    switch (auth.status) {
      case AuthStatus.unknown:
        return const Scaffold(
          body: Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          ),
        );
      case AuthStatus.unauthenticated:
        return const LoginScreen();
      case AuthStatus.authenticated:
        return MekanWorkbench(app: application);
    }
  }
}

class _ErrorApp extends StatelessWidget {
  final String error;
  const _ErrorApp({required this.error});

  @override
  Widget build(BuildContext context) {
    final firstLine = error.split('\n').first.trim();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildMekanTheme(brightness: Brightness.light),
      home: Scaffold(
        backgroundColor: MekanLightSurfaces.canvas,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MekanZeka başlatılamadı',
                    style: TextStyle(
                      color: MekanColorPrimitives.lightDanger,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    firstLine.isEmpty
                        ? 'Beklenmeyen bir hata oluştu.'
                        : firstLine,
                    style: const TextStyle(
                      color: MekanColorPrimitives.lightTextPrimary,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text(
                      'Teknik ayrıntı',
                      style: TextStyle(fontSize: 13),
                    ),
                    children: [
                      SelectableText(
                        error,
                        style: const TextStyle(
                          color: MekanColorPrimitives.lightTextSecondary,
                          fontSize: 11,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
