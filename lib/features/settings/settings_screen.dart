import 'package:flutter/material.dart';
import '../../core/localization.dart';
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
    final s = AppStrings.of(context);
    final ctrl = TextEditingController(text: profile.name);
    final n = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(s.t('settings.nameTitle')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: s.t('settings.nameHint')),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.t('settings.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: Text(s.t('settings.save'))),
        ],
      ),
    );
    if (n != null) await profile.setName(n);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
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
              stagger(SectionHeader(s.t('settings.appearance'))),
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
                          segments: [
                            ButtonSegment(
                                value: ThemeMode.system,
                                icon: Icon(Icons.brightness_auto_rounded),
                                label: Text(s.t('settings.auto'))),
                            ButtonSegment(
                                value: ThemeMode.light,
                                icon: Icon(Icons.light_mode_rounded),
                                label: Text(s.t('settings.light'))),
                            ButtonSegment(
                                value: ThemeMode.dark,
                                icon: Icon(Icons.dark_mode_rounded),
                                label: Text(s.t('settings.dark'))),
                          ],
                          selected: {controller.mode},
                          onSelectionChanged: (v) =>
                              controller.setMode(v.first),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(s.t('settings.colourTheme'),
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(s.t('settings.themeHint'),
                          style: TextStyle(
                              fontSize: 12.5, color: cs.onSurfaceVariant)),
                      const SizedBox(height: 10),
                      ThemePicker(controller: controller),
                      const SizedBox(height: 4),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: controller.colorBlindSafe,
                        onChanged: (v) => controller.setColorBlindSafe(v),
                        title: Text(s.t('settings.colourBlind')),
                        subtitle: Text(s.t('settings.colourBlindHint')),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: controller.useDynamicColor,
                        onChanged: (v) => controller.setUseDynamicColor(v),
                        title: Text(s.t('settings.dynamicColour')),
                        subtitle: Text(s.t('settings.dynamicHint')),
                      ),
                      if (LanguageController.offerSwahili) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Text(s.t('settings.language'),
                                style: TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w700)),
                          ],
                        ),
                        Text(s.t('settings.languageHint'),
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              label: Text(s.t('welcome.english')),
                              selected:
                                  LocalizationScope.of(context).language ==
                                      LanguageController.english,
                              onSelected: (_) => LocalizationScope.of(context)
                                  .setLanguage(LanguageController.english),
                            ),
                            ChoiceChip(
                              label: Text(s.t('welcome.swahili')),
                              selected:
                                  LocalizationScope.of(context).language ==
                                      LanguageController.swahili,
                              onSelected: (_) => LocalizationScope.of(context)
                                  .setLanguage(LanguageController.swahili),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              )),
              stagger(SectionHeader(s.t('settings.security'))),
              if (appLockController != null)
                stagger(item(
                  Icons.lock_outline_rounded,
                  s.t('settings.appLock'),
                  s.t('settings.appLockHint'),
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          AppLockSettingsScreen(controller: appLockController!),
                    ),
                  ),
                )),
              stagger(SectionHeader(s.t('settings.data'))),
              stagger(item(Icons.sms_rounded, s.t('settings.importSms'),
                  s.t('settings.importSmsHint'), () => runImport(context, db))),
              const SizedBox(height: 10),
              stagger(item(Icons.category_rounded, s.t('settings.categories'),
                  s.t('settings.categoriesHint'), () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => CategoriesScreen(db: db)));
              }, color: AppColors.chart[1])),
              const SizedBox(height: 10),
              stagger(item(Icons.tune_rounded, s.t('settings.rules'),
                  s.t('settings.rulesHint'), () {
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => RulesScreen(db: db)));
              })),
              const SizedBox(height: 10),
              stagger(item(Icons.backup_table_rounded, s.t('settings.backup'),
                  s.t('settings.backupHint'), () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ExportBackupScreen(db: db)));
              })),
              const SizedBox(height: 24),
              Center(
                child: Text(s.t('settings.privacy'),
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
