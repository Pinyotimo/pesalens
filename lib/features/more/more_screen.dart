import 'package:flutter/material.dart';
import '../../core/localization.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/profile.dart';
import '../../core/widgets.dart';
import '../../core/theme.dart';
import '../../data/database.dart';
import '../assets/assets_screen.dart';
import '../charts/analysis_screen.dart';
import '../goals/goals_screen.dart';
import '../help/help_screen.dart';
import '../shell/guidance.dart';
import '../../core/security/app_lock_controller.dart';
import '../ai/ai_insights_screen.dart';
import '../categories/category_ui.dart';
import '../more/about_screen.dart';
import '../more/nse_market_screen.dart';
import '../more/sms_permissions_screen.dart';
import '../more/tags_screen.dart';
import '../notifications/notifications_settings_screen.dart';
import '../privacy/privacy_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/settings_screen.dart';

/// Hub for everything that doesn't own a bottom tab.
class MoreScreen extends StatelessWidget {
  final AppDb db;
  final ThemeController themeController;
  final ProfileController profile;
  final AppLockController? appLockController;

  const MoreScreen({
    super.key,
    required this.db,
    required this.themeController,
    required this.profile,
    this.appLockController,
  });

  void _open(BuildContext context, Widget screen) =>
      Navigator.push(context, appRoute((_) => screen));

  void _openSettings(BuildContext context) => _open(
        context,
        SettingsScreen(
          db: db,
          controller: themeController,
          profile: profile,
          appLockController: appLockController,
        ),
      );

  Future<void> _share(BuildContext context) {
    final s = AppStrings.of(context);
    return SharePlus.instance.share(
      ShareParams(
        text: s.t('more.shareText'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('more.title'))),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            FadeSlideIn(
              index: 0,
              child: SoftCard(
                onTap: () => _openSettings(context),
                child: Row(children: [
                  CircleAvatar(
                    backgroundColor: cs.primary.withValues(alpha: 0.15),
                    child: Text(profile.initials,
                        style: TextStyle(color: cs.primary, fontSize: 18)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.name.isEmpty
                              ? s.t('more.addName')
                              : profile.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.t('more.profileSubtitle'),
                          style: TextStyle(
                              fontSize: 12.5, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            ..._group(
              context,
              s.t('more.sec.money'),
              s.t('more.sec.moneyDesc'),
              [
                _tile(
                  context,
                  icon: Icons.account_balance_wallet_rounded,
                  title: s.t('more.assetsTitle'),
                  subtitle: s.t('more.assetsSubtitle'),
                  onTap: () => _open(context, AssetsScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.savings_rounded,
                  title: s.t('more.goalsTitle'),
                  subtitle: s.t('more.goalsSubtitle'),
                  onTap: () => _open(context, GoalsScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.sell_rounded,
                  title: s.t('more.categoriesTitle'),
                  subtitle: s.t('more.categoriesSubtitle'),
                  onTap: () => _open(context, CategoriesScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.label_rounded,
                  title: s.t('more.tagsTitle'),
                  subtitle: s.t('more.tagsSubtitle'),
                  onTap: () => _open(context, TagsScreen(db: db)),
                ),
              ],
            ),
            ..._group(
              context,
              s.t('more.sec.insights'),
              s.t('more.sec.insightsDesc'),
              [
                _tile(
                  context,
                  icon: Icons.donut_large_rounded,
                  title: s.t('analysis.title'),
                  subtitle: s.t('more.analysisSubtitle'),
                  onTap: () => _open(context, AnalysisScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.insights_rounded,
                  title: s.t('more.reportsTitle'),
                  subtitle: s.t('more.reportsSubtitle'),
                  onTap: () => _open(context, ReportsScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.auto_awesome_rounded,
                  title: s.t('more.aiTitle'),
                  subtitle: s.t('more.aiSubtitle'),
                  onTap: () => _open(context, AiInsightsScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.trending_up_rounded,
                  title: s.t('more.nseTitle'),
                  subtitle: s.t('more.nseSubtitle'),
                  onTap: () => _open(context, NseMarketScreen(db: db)),
                ),
              ],
            ),
            ..._group(
              context,
              s.t('more.sec.data'),
              s.t('more.sec.dataDesc'),
              [
                _tile(
                  context,
                  icon: Icons.sms_outlined,
                  title: s.t('more.smsTitle'),
                  subtitle: s.t('more.smsSubtitle'),
                  onTap: () => _open(context, SmsPermissionsScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.backup_outlined,
                  title: s.t('more.backupTitle'),
                  subtitle: s.t('more.backupSubtitle'),
                  onTap: () => _openSettings(context),
                ),
                _tile(
                  context,
                  icon: Icons.notifications_active_outlined,
                  title: s.t('more.notificationsTitle'),
                  subtitle: s.t('more.notificationsSubtitle'),
                  onTap: () =>
                      _open(context, NotificationsSettingsScreen(db: db)),
                ),
              ],
            ),
            ..._group(
              context,
              s.t('more.sec.privacy'),
              s.t('more.sec.privacyDesc'),
              [
                _tile(
                  context,
                  icon: Icons.privacy_tip_outlined,
                  title: s.t('more.privacyTitle'),
                  subtitle: s.t('more.privacySubtitle'),
                  onTap: () => _open(context, const PrivacyScreen()),
                ),
                _tile(
                  context,
                  icon: Icons.lock_outline_rounded,
                  title: s.t('more.lockTitle'),
                  subtitle: s.t('more.lockSubtitle'),
                  onTap: () => _openSettings(context),
                ),
              ],
            ),
            ..._group(
              context,
              s.t('more.sec.help'),
              s.t('more.sec.helpDesc'),
              [
                _tile(
                  context,
                  icon: Icons.help_outline_rounded,
                  title: s.t('more.helpTitle'),
                  subtitle: s.t('more.helpSubtitle'),
                  onTap: () => _open(context, HelpScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.info_outline_rounded,
                  title: s.t('more.aboutTitle'),
                  subtitle: s.t('more.aboutSubtitle'),
                  onTap: () => _open(
                    context,
                    AboutScreen(
                      db: db,
                      profile: profile,
                      themeController: themeController,
                    ),
                  ),
                ),
                _tile(
                  context,
                  icon: Icons.ios_share_rounded,
                  title: s.t('more.shareTitle'),
                  subtitle: s.t('more.shareSubtitle'),
                  onTap: () => _share(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _group(
    BuildContext context,
    String title,
    String description,
    List<Widget> tiles,
  ) {
    final cs = Theme.of(context).colorScheme;
    return [
      Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              Text(description,
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            ],
          ),
        ),
      ),
      for (final tile in tiles) ...[tile, const SizedBox(height: 8)],
    ];
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return FadeSlideIn(
      index: 0,
      child: SoftCard(
        onTap: onTap,
        child: Row(children: [
          IconBadge(icon: icon, color: cs.primary, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style:
                        TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, size: 20),
        ]),
      ),
    );
  }
}
