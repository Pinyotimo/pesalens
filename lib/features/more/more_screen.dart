import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/profile.dart';
import '../../core/widgets.dart';
import '../../core/theme.dart';
import '../../data/database.dart';
import '../assets/assets_screen.dart';
import '../ai/ai_insights_screen.dart';
import '../categories/category_ui.dart';
import '../more/about_screen.dart';
import '../more/nse_market_screen.dart';
import '../more/sms_permissions_screen.dart';
import '../more/tags_screen.dart';
import '../notifications/notifications_settings_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/settings_screen.dart';

/// Hub for everything that doesn't own a bottom tab.
class MoreScreen extends StatelessWidget {
  final AppDb db;
  final ThemeController themeController;
  final ProfileController profile;

  const MoreScreen({
    super.key,
    required this.db,
    required this.themeController,
    required this.profile,
  });

  void _open(BuildContext context, Widget screen) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => screen),
      );

  Future<void> _share() {
    return SharePlus.instance.share(
      ShareParams(
        text: 'I track my M-Pesa spending and NSE holdings in Pesa Planner — '
            'offline-first, on-device. Give it a go: https://example.com/mpesa_planner',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            FadeSlideIn(
              index: 0,
              child: SoftCard(
                onTap: () => _open(
                  context,
                  SettingsScreen(
                    db: db,
                    controller: themeController,
                    profile: profile,
                  ),
                ),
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
                          profile.name.isEmpty ? 'Add your name' : profile.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Profile, theme and appearance',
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
                          'Money & Assets',
                          [
                            _tile(
                              context,
                              icon: Icons.account_balance_wallet_rounded,
                              title: 'Assets',
                              subtitle: 'Cash, savings, loans and net worth',
                              onTap: () => _open(context, AssetsScreen(db: db)),
                            ),
                          ],
                        ),
                        ..._group(
                          context,
                          'Analytics & Markets',
              [
                _tile(
                  context,
                  icon: Icons.insights_rounded,
                  title: 'Reports',
                  subtitle: 'Daily to annual, top payees, fees & Fuliza',
                  onTap: () => _open(context, ReportsScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.auto_awesome_rounded,
                  title: 'AI Insights',
                  subtitle: 'Batch-categorise payees with the proxy',
                  onTap: () => _open(context, AiInsightsScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.trending_up_rounded,
                  title: 'NSE Market Watchout',
                  subtitle: 'Watchlist and market status',
                  onTap: () => _open(context, NseMarketScreen(db: db)),
                ),
              ],
            ),
            ..._group(
              context,
              'Organization',
              [
                _tile(
                  context,
                  icon: Icons.sell_rounded,
                  title: 'Manage Categories',
                  subtitle: 'Built-in and custom categories',
                  onTap: () => _open(context, CategoriesScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.label_rounded,
                  title: 'Manage Tags',
                  subtitle: 'Custom tags and saved payee rules',
                  onTap: () => _open(context, TagsScreen(db: db)),
                ),
              ],
            ),
            ..._group(
              context,
              'Permissions & Preferences',
              [
                _tile(
                  context,
                  icon: Icons.sms_outlined,
                  title: 'M-Pesa Messages & Permissions',
                  subtitle: 'SMS access, disclosure and re-import',
                  onTap: () => _open(context, SmsPermissionsScreen(db: db)),
                ),
                _tile(
                  context,
                  icon: Icons.notifications_active_outlined,
                  title: 'Notifications',
                  subtitle: 'Budget alerts, weekly summary, NSE alerts',
                  onTap: () =>
                      _open(context, const NotificationsSettingsScreen()),
                ),
                _tile(
                  context,
                  icon: Icons.person_outline_rounded,
                  title: 'Profile',
                  subtitle: 'Name, theme mode and data options',
                  onTap: () => _open(
                    context,
                    SettingsScreen(
                      db: db,
                      controller: themeController,
                      profile: profile,
                    ),
                  ),
                ),
              ],
            ),
            ..._group(
                          context,
                          'Community',
                          [
                            _tile(
                              context,
                              icon: Icons.info_outline_rounded,
                              title: 'About',
                              subtitle: 'Why Pesa Planner, privacy and data',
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
                              title: 'Share with Friends',
                              subtitle: 'Invite someone to track M-Pesa & NSE',
                              onTap: _share,
                            ),
                          ],
                        ),
          ],
        ),
      ),
    );
  }

  List<Widget> _group(BuildContext context, String title, List<Widget> tiles) =>
      [
        SectionHeader(title),
        const SizedBox(height: 8),
        ...tiles,
        const SizedBox(height: 14),
      ];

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
