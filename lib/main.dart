import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/preferences.dart';
import 'core/services.dart';
import 'features/telemetry/presentation/controller.dart';
import 'features/telemetry/presentation/dashboard.dart';
import 'features/telemetry/presentation/settings.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = SharedPreferencesAsync();
  final appearance = await loadAppearance(preferences);
  AppConfig? config;
  try {
    config = AppConfig.fromEnvironment();
  } on FormatException {
    // The app shows a localized endpoint error before starting telemetry.
  }
  runApp(
    ProviderScope(
      overrides: [
        if (config != null) configProvider.overrideWithValue(config),
        initialAppearanceProvider.overrideWithValue(appearance),
        preferencesStoreProvider.overrideWithValue(preferences.setString),
      ],
      child: GreenhouseApp(
        invalidConfig: config == null,
        autoRefresh: config != null,
      ),
    ),
  );
}

class GreenhouseApp extends ConsumerStatefulWidget {
  const GreenhouseApp({
    super.key,
    this.invalidConfig = false,
    this.autoRefresh = false,
  });
  final bool invalidConfig;
  final bool autoRefresh;

  @override
  ConsumerState<GreenhouseApp> createState() => _GreenhouseAppState();
}

class _GreenhouseAppState extends ConsumerState<GreenhouseApp> {
  Timer? _refresh;
  late final _router = GoRouter(
    redirect: (context, state) =>
        widget.invalidConfig && state.uri.path != '/' ? '/' : null,
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => widget.invalidConfig
            ? Scaffold(
                body: Center(
                  child: Text(AppLocalizations.of(context)!.configError),
                ),
              )
            : const PulseShell(0),
      ),
      GoRoute(
        path: '/timeline',
        builder: (context, state) => const PulseShell(1),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      ),
    ],
  );

  @override
  void initState() {
    super.initState();
    if (widget.autoRefresh) {
      _refresh = Timer.periodic(const Duration(seconds: 30), (_) {
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.resumed) {
          unawaited(ref.read(pulseProvider.notifier).refresh());
        }
      });
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appearance = ref.watch(appearanceProvider);
    return MaterialApp.router(
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context)!.app,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale(appearance.language),
      themeMode: appearance.theme,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
    );
  }
}

ThemeData _theme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xff27624b),
    brightness: brightness,
    surface: light ? const Color(0xfff7faf3) : const Color(0xff171e19),
    secondaryContainer: light
        ? const Color(0xffdce9d9)
        : const Color(0xff324138),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    cardTheme: CardThemeData(
      color: light ? const Color(0xffedf4e8) : const Color(0xff232e26),
    ),
  );
}
