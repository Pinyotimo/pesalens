import 'package:flutter/material.dart';

import '../../core/profile.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../welcome/onboarding_controller.dart';
import '../welcome/welcome_screen.dart';
import '../welcome/why_pesa_planner.dart';

const String _appVersion = '0.1.0+1';

/// About screen: the "Why Pesa Planner" case, privacy/data notes, permissions
/// and a replay entry point for the first-run flow.
class AboutScreen extends StatefulWidget {
  final AppDb db;
  final ProfileController profile;
  final ThemeController themeController;

  const AboutScreen({
    super.key,
    required this.db,
    required this.profile,
    required this.themeController,
  });

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final OnboardingController _onboarding =
      OnboardingController(profile: widget.profile);

  @override
  void initState() {
    super.initState();
    _onboarding.load();
  }

  @override
  void dispose() {
    _onboarding.dispose();
    super.dispose();
  }

  Future<void> _replay() async {
    await _onboarding.load();
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => WelcomeScreen(
          db: widget.db,
          profile: widget.profile,
          themeController: widget.themeController,
          onboarding: _onboarding,
          replay: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            FadeSlideIn(
              index: 0,
              child: HeroCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Icon(
                            Icons.account_balance_wallet_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pesa Planner',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              Text(
                                'Offline-first M-Pesa money, budgets and NSE '
                                'market watch.',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontSize: 13,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        _AboutChip(Icons.offline_bolt_rounded, 'On device'),
                        const SizedBox(width: 8),
                        _AboutChip(Icons.lock_outline_rounded, 'No account'),
                        const SizedBox(width: 8),
                        _AboutChip(Icons.sms_rounded, 'M-Pesa'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FadeSlideIn(
              index: 1,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Why Pesa Planner',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 10),
                    const WhyPesaPlannerSection(showHeading: false),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 2,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Privacy and data',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    _aboutLine(
                      Icons.storage,
                      'Stored on this device',
                      'Transactions, budgets, categories and settings live in a '
                          'local database on your phone.',
                    ),
                    _aboutLine(
                      Icons.person_outline_rounded,
                      'No account',
                      'There is no sign-in and no profile account. Your data is '
                          'not tied to a server.',
                    ),
                    _aboutLine(
                      Icons.cloud_off_rounded,
                      'No uploads',
                      'SMS is parsed on the device. AI is optional and off unless '
                          'you explicitly turn it on; this app never sends data for '
                          'the local insights on Home.',
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Uninstalling the app removes its local database. Export a '
                      'backup first if you want to keep your data.',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 3,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Permissions',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    _aboutLine(
                      Icons.sms_outlined,
                      'SMS (optional)',
                      'Requested only if you choose to import messages. If you '
                          'decline, you can still add transactions manually or '
                          'import a CSV statement from More > M-Pesa Messages.',
                    ),
                    _aboutLine(
                      Icons.notifications_active_outlined,
                      'Notifications (optional)',
                      'Budget alerts and summaries, only if you enable them.',
                    ),
                    _aboutLine(
                      Icons.lock_outline_rounded,
                      'App lock (planned)',
                      'Optional biometric/PIN protection is not part of this '
                          'build. No lock control is shown because it is not enabled.',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 4,
              child: SoftCard(
                onTap: _replay,
                child: Row(
                  children: [
                    IconBadge(
                      icon: Icons.replay_rounded,
                      color: cs.primary,
                      size: 44,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Replay onboarding',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            'Run the first-run flow again. Your name, budgets '
                            'and data stay.',
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 20),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Text(
                'Pesa Planner $_appVersion · Made for M-Pesa users in Kenya.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _aboutLine(
    IconData icon,
    String title,
    String body,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 2),
                Text(body,
                    style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: cs.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _AboutChip(this.icon, this.label);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      );
}
