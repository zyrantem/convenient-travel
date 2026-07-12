import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'screens/navigation_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/report_screen.dart';
import 'screens/route_preview_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/trends_screen.dart';
import 'state/app_state.dart';

class GlideApp extends StatelessWidget {
  const GlideApp({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    Widget screen;
    switch (app.screen) {
      case 'onb':
        screen = const OnboardingScreen();
      case 'home':
        screen = const HomeScreen();
      case 'preview':
        screen = const RoutePreviewScreen();
      case 'nav':
        screen = const NavigationScreen();
      case 'report':
        screen = const ReportScreen();
      case 'trends':
        screen = const TrendsScreen();
      case 'settings':
        screen = const SettingsScreen();
      default:
        screen = const HomeScreen();
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 520),
      reverseDuration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final slide = Tween<Offset>(
          begin: const Offset(.055, .025),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: slide,
            child: ScaleTransition(
              scale: Tween<double>(begin: .985, end: 1).animate(animation),
              child: child,
            ),
          ),
        );
      },
      child: KeyedSubtree(key: ValueKey(app.screen), child: screen),
    );
  }
}
