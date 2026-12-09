import 'package:flutter/material.dart';
import '../../core/profile.dart';
import '../../core/security/app_lock_controller.dart';
import '../security/app_lock_settings_screen.dart';
import '../../core/theme.dart';
import '../../core/theme_picker.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../rules/rules_screen.dart';
import '../categories/category_ui.dart';
import '../import/import_ui.dart';
import 'export_backup.dart';

class SettingsScreen extends StatelessWidget {
  final AppDb db;
  final ThemeController controller;
  final ProfileController profile;
  final AppLockController? appLockController;
  const SettingsScreen(
      {super.key,
      required this.db,
      required this.controller,
      required this.profile,
      this.appLockController});

  Future<void> _editName(BuildContext context) async {
    final ctrl = TextEditingController(text: profile.name);
    final n = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration:
              const InputDecoration(hintText: 'What should we call you?'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('Save')),
        ],
      ),
    );
    if (n != null) await profile.setName(n);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    var i = 0;
    Widget stagger(Widget w) => FadeSlideIn(index: i++, child: w);

    Widget item(IconData icon, String title, String sub, VoidCallback onTap,
            {Color? color}) =>
        SoftCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            IconBadge(icon: icon, color: color ?? cs.primary, size: 42),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(sub,
                        style: TextStyle(
                            fontSize: 12.5, color: cs.onSurfaceVariant)),
                  ]),
            ),
            Icon(Icons.chevron_right_rounded, color: cs.outline),
          ]),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ContentWidth(
        maxWidth: 640,
        child: ListenableBuilder(
          listenable: Listenable.merge([controller, profile]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              stagger(SoftCard(
                child: Row(children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: cs.primaryContainer,
                    child: Text(profile.initials,
                        style: TextStyle(
                            color: cs.onPrimaryContainer,
                            fontWeight: FontWeight.w800,
                            fontSize: 20)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              profile.name.isEmpty
                                  ? 'Add your name'
                                  : profile.name,
                              style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: cs.onSurface)),
                          Text('Pesa Planner',
                              style: TextStyle(color: cs.onSurfaceVariant)),
                        ]),
                  ),
                  IconButton(
                      tooltip: 'Edit name',
                      onPressed: () => _editName(context),
                      icon:
                          Icon(Icons.edit_rounded, color: cs.onSurfaceVariant)),
                ]),
              )),
              stagger(const SectionHeader('Appearance')),
              stagger(SoftCard(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                                value: ThemeMode.system,
                                icon: Icon(Icons.brightness_auto_rounded),
                                label: Text('Auto')),
                            ButtonSegment(
                                value: ThemeMode.light,
                                icon: Icon(Icons.light_mode_rounded),
                                label: Text('Light')),
                            ButtonSegment(
                                value: ThemeMode.dark,
                                icon: Icon(Icons.dark_mode_rounded),
                                label: Text('Dark')),
                          ],
                          selected: {controller.mode},
                          onSelectionChanged: (v) =>
                              controller.setMode(v.first),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('Colour theme',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('Choose the palette used across the app.',
                          style: TextStyle(
                              fontSize: 12.5, color: cs.onSurfaceVariant)),
                      const SizedBox(height: 10),
                      ThemePicker(controller: controller),
                      const SizedBox(height: 4),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: controller.useDynamicColor,
                        onChanged: (v) => controller.setUseDynamicColor(v),
                        title: const Text('Material You dynamic colours'),
                        subtitle: const Text(
                            'Follow your wallpaper and system accent on Android 12+'),
                      ),
                    ],
                  ),
                ),
              )),
              stagger(const SectionHeader('Security')),
              if (appLockController != null)
                stagger(item(
                  Icons.lock_outline_rounded,
                  'App lock',
                  'PIN or biometrics, lock on background',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AppLockSettingsScreen(
                          controller: appLockController!),
                    ),
                  ),
                )),
              stagger(const SectionHeader('Data')),
              stagger(item(
                  Icons.sms_rounded,
                  'Import M-Pesa messages',
                  'Read your whole inbox and add new transactions',
                  () => runImport(context, db))),
              const SizedBox(height: 10),
              stagger(item(Icons.category_rounded, 'Manage categories',
                  'Add, rename or delete your own categories', () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => CategoriesScreen(db: db)));
              }, color: AppColors.chart[1])),
              const SizedBox(height: 10),
              stagger(item(Icons.tune_rounded, 'Saved payee rules',
                  'Auto-categorisation overrides — edit or delete', () {
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => RulesScreen(db: db)));
              })),
              const SizedBox(height: 10),
              stagger(item(Icons.backup_table_rounded, 'Back up & restore',
                  'Export a CSV and database backup, or restore one', () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ExportBackupScreen(db: db)));
              })),
              const SizedBox(height: 24),
              Center(
                child: Text('Everything stays on your phone.',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
