import 'package:flutter/material.dart';
import 'core/profile.dart';
import 'core/theme.dart';
import 'data/database.dart';
import 'features/shell/app_shell.dart';
import 'features/welcome/welcome_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final theme = ThemeController();
  final profile = ProfileController();
  final db = AppDb();
  // Rows written before the `source` column existed have NULL there.
  await db.backfillSource();
  await Future.wait([theme.load(), profile.load()]);
  runApp(MpesaPlannerApp(db: db, themeController: theme, profile: profile));
}

class MpesaPlannerApp extends StatelessWidget {
  final AppDb db;
  final ThemeController themeController;
  final ProfileController profile;
  const MpesaPlannerApp(
      {super.key,
      required this.db,
      required this.themeController,
      required this.profile});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([themeController, profile]),
        builder: (_, __) => MaterialApp(
          title: 'Pesa Planner',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: themeController.mode,
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 500),
            child: profile.onboarded
                ? AppShell(
                    key: const ValueKey('shell'),
                    db: db,
                    themeController: themeController,
                    profile: profile)
                : WelcomeScreen(
                    key: const ValueKey('welcome'), db: db, profile: profile),
          ),
        ),
      );
}
