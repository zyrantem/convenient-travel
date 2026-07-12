import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'config/env.dart';
import 'firebase_options.dart';
import 'services/api_auth.dart';
import 'services/geolocation.dart';
import 'services/route_api.dart';
import 'services/storage.dart';
import 'state/app_state.dart';
import 'theme/tokens.dart';
import 'widgets/glide_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  ErrorWidget.builder = (details) {
    return Material(
      color: const Color(0xFFF3EFE6),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            details.exceptionAsString(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFC4796A), fontSize: 14),
          ),
        ),
      ),
    );
  };

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exceptionAsString()}');
  };

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await ApiAuth.bootstrap();
  } catch (e, st) {
    debugPrint('Firebase bootstrap failed: $e\n$st');
  }

  if (Env.hasMapboxToken) {
    MapboxOptions.setAccessToken(Env.mapboxAccessToken);
  } else {
    debugPrint(
      'MAPBOX_ACCESS_TOKEN not set — navigation uses flutter_map fallback.',
    );
  }

  runApp(const GlideAppShell());
}

/// Shows a visible splash on frame 1, then mounts the full app once [AppState] is ready.
class GlideAppShell extends StatefulWidget {
  const GlideAppShell({super.key});

  @override
  State<GlideAppShell> createState() => _GlideAppShellState();
}

class _GlideAppShellState extends State<GlideAppShell> {
  AppState? _appState;
  String? _bootError;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final appState = AppState(
        storage: StorageService(),
        routeApi: RouteApi(),
        geolocation: GeolocationService(),
      );
      await appState.init();
      if (!mounted) return;
      setState(() => _appState = appState);
    } catch (e, st) {
      debugPrint('App boot failed: $e\n$st');
      if (!mounted) return;
      setState(() => _bootError = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_appState == null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: GlideColors.light.bg,
          body: Center(
            child: _bootError != null
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _bootError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFC4796A)),
                    ),
                  )
                : const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIconMark(size: 64, radius: 16),
                      SizedBox(height: 16),
                      Text(
                        'Glide',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF2B3138),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    return GlideRoot(appState: _appState!);
  }
}

class GlideRoot extends StatelessWidget {
  const GlideRoot({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final isDark = appState.resolveDark(
          MediaQuery.platformBrightnessOf(context),
        );

        return ChangeNotifierProvider.value(
          value: appState,
          child: MaterialApp(
            title: 'Glide',
            locale: Locale(appState.languageCode),
            supportedLocales: const [Locale('en'), Locale('pl')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            debugShowCheckedModeBanner: false,
            theme: buildGlideTheme(isDark),
            builder: (context, child) {
              return DefaultTextStyle(
                style: const TextStyle(
                  fontFamily: 'Nunito',
                  fontFamilyFallback: ['.AppleSystemUIFont', 'sans-serif'],
                ),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: const _BootstrapScreen(),
          ),
        );
      },
    );
  }
}

class _BootstrapScreen extends StatelessWidget {
  const _BootstrapScreen();

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    return const GlideApp();
  }
}

/// Compile-time API base for release builds.
String get configuredApiBase => Env.apiBase;
