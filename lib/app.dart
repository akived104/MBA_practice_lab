import 'package:flutter/material.dart';

import 'data/app_store.dart';
import 'data/models.dart';
import 'ui/screens/auth_screen.dart';
import 'ui/screens/home_shell.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/store_scope.dart';

class PracticeLabApp extends StatelessWidget {
  const PracticeLabApp({super.key, required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final prefs =
              store.profile?.accessibility ?? const AccessibilityPrefs();
          return MaterialApp(
            title: 'MBA Practice Lab',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light, prefs),
            darkTheme: buildTheme(Brightness.dark, prefs),
            themeMode: switch (prefs.themeMode) {
              'light' => ThemeMode.light,
              'dark' => ThemeMode.dark,
              _ => ThemeMode.system,
            },
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(
                  textScaler: TextScaler.linear(
                      mq.textScaler.scale(1) * prefs.textScale),
                  disableAnimations:
                      mq.disableAnimations || prefs.reduceMotion,
                ),
                child: child!,
              );
            },
            home: store.account == null
                ? const AuthScreen()
                : store.profile == null
                    ? OnboardingScreen(key: ValueKey(store.account!.id))
                    : HomeShell(key: ValueKey(store.account!.id)),
          );
        },
      ),
    );
  }
}

ThemeData buildTheme(Brightness b, AccessibilityPrefs prefs) {
  final scheme = prefs.highContrast
      ? (b == Brightness.light
          ? const ColorScheme.highContrastLight()
          : const ColorScheme.highContrastDark())
      : ColorScheme.fromSeed(
          seedColor: const Color(0xFF1F5F8B), brightness: b);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    appBarTheme: const AppBarTheme(
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
    ),
    pageTransitionsTheme: prefs.reduceMotion
        ? const PageTransitionsTheme(builders: {
            TargetPlatform.android: _NoTransition(),
            TargetPlatform.iOS: _NoTransition(),
            TargetPlatform.linux: _NoTransition(),
            TargetPlatform.macOS: _NoTransition(),
            TargetPlatform.windows: _NoTransition(),
            TargetPlatform.fuchsia: _NoTransition(),
          })
        : null,
  );
}

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context,
          Animation<double> animation, Animation<double> secondary, Widget child) =>
      child;
}
