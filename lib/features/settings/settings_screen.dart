import 'package:flutter/material.dart';
import '../../core/profile.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../rules/rules_screen.dart';
import '../categories/category_ui.dart';
import '../import/import_ui.dart';

class SettingsScreen extends StatelessWidget {
  final AppDb db;
  final ThemeController controller;
  final ProfileController profile;
  const SettingsScreen(
      {super.key,
      required this.db,
      required this.controller,
      required this.profile});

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
              stagger(HeroCard(
                child: Row(children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: Colors.white.withValues(alpha: 0.22),
                    child: Text(profile.initials,
                        style: const TextStyle(
                            color: Colors.white,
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
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w800)),
                          Text('Pesa Planner',
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.8))),
                        ]),
                  ),
                  IconButton(
                      onPressed: () => _editName(context),
                      icon: const Icon(Icons.edit_rounded)),
                ]),
              )),
              stagger(const SectionHeader('Appearance')),
              stagger(SoftCard(
                child: SizedBox(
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
                    onSelectionChanged: (v) => controller.setMode(v.first),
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
