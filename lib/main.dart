import 'package:flutter/material.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'core/localization.dart';
import 'core/profile.dart';
import 'core/security/app_lock_controller.dart';
import 'core/security/app_lock_screen.dart';
import 'core/theme.dart';
import 'data/database.dart';
import 'features/import/sms_auto_sync.dart';
import 'features/shell/app_shell.dart';
import 'features/welcome/welcome_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final theme = ThemeController();
  final profile = ProfileController();
  final appLock = AppLockController();
  final language = LanguageController();
  final db = AppDb();
  // Rows written before the `source` column existed have NULL there.
  await db.backfillSource();
  await Future.wait([
    theme.load(),
    profile.load(),
    appLock.load(),
    language.load(),
  ]);
  runApp(MpesaPlannerApp(
      db: db,
      themeController: theme,
      profile: profile,
      appLockController: appLock,
      language: language));
}

class MpesaPlannerApp extends StatelessWidget {
  final AppDb db;
  final ThemeController themeController;
  final ProfileController profile;
  final AppLockController? appLockController;
  final LanguageController language;
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  MpesaPlannerApp(
      {super.key,
      required this.db,
      required this.themeController,
      required this.profile,
      required this.language,
      this.appLockController});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([
          themeController,
          profile,
          language,
          if (appLockController != null) appLockController!,
        ]),
        builder: (_, __) => LocalizationScope(
          notifier: language,
          child: DynamicColorBuilder(
            builder: (light, dark) {
              final useDynamic = themeController.useDynamicColor &&
                  light != null &&
                  dark != null;
              return MaterialApp(
                title: 'Pesa Planner',
                debugShowCheckedModeBanner: false,
                theme: buildTheme(Brightness.light,
                    dynamicScheme: useDynamic ? light : null),
                darkTheme: buildTheme(Brightness.dark,
                    dynamicScheme: useDynamic ? dark : null),
                themeMode: themeController.mode,
                navigatorKey: navigatorKey,
                builder: (context, navigator) {
                  final child = SmsAutoSync(
                      db: db,
                      enabled: profile.onboarded,
                      child: navigator ?? const SizedBox.shrink());
                  return appLockController == null
                      ? child
                      : AppLockGate(
                          controller: appLockController!,
                          navigatorKey: navigatorKey,
                          child: child,
                        );
                },
                home: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 500),
                  child: profile.onboarded
                      ? AppShell(
                          key: const ValueKey('shell'),
                          db: db,
                          themeController: themeController,
                          profile: profile,
                          appLockController: appLockController)
                      : WelcomeScreen(
                          key: const ValueKey('welcome'),
                          db: db,
                          profile: profile,
                          themeController: themeController,
                          appLockController: appLockController),
                ),
              );
            },
          ),
        ),
      );
}
