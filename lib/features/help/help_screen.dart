import 'package:flutter/material.dart';

import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../more/sms_permissions_screen.dart';
import '../privacy/privacy_screen.dart';
import '../shell/guidance.dart';

/// Getting started, Android restricted-settings SMS steps, FAQ and privacy.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key, required this.db});

  final AppDb db;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    Widget info(IconData icon, String title, String body, {Widget? action}) =>
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                IconBadge(icon: icon, color: cs.primary, size: 40),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(title,
                        style: Theme.of(context).textTheme.titleMedium)),
              ]),
              const SizedBox(height: 10),
              Text(body, style: const TextStyle(height: 1.45)),
              if (action != null) ...[const SizedBox(height: 8), action],
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(s.t('help.title'))),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            info(Icons.flag_rounded, s.t('help.startTitle'),
                s.t('help.startBody')),
            const SizedBox(height: 12),
            info(
              Icons.sms_failed_outlined,
              s.t('help.restrictedTitle'),
              s.t('help.restrictedBody'),
              action: TextButton.icon(
                style: AppTouch.button,
                icon: const Icon(Icons.open_in_new_rounded),
                label: Text(s.t('help.openSms')),
                onPressed: () => Navigator.push(
                    context, appRoute((_) => SmsPermissionsScreen(db: db))),
              ),
            ),
            SectionHeader(s.t('help.faqTitle')),
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (var i = 1; i <= 5; i++)
                  ExpansionTile(
                    key: ValueKey('faq-$i'),
                    shape: const Border(),
                    collapsedShape: const Border(),
                    title: Text(s.t('help.faq${i}q'),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(s.t('help.faq${i}a'))],
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            info(
              Icons.lock_outline_rounded,
              s.t('help.privacyTitle'),
              s.t('help.privacyBody'),
              action: TextButton.icon(
                style: AppTouch.button,
                icon: const Icon(Icons.privacy_tip_outlined),
                label: Text(s.t('help.openPrivacy')),
                onPressed: () => Navigator.push(
                    context, appRoute((_) => const PrivacyScreen())),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
