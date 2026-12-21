import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/localization.dart';
import '../../core/network_policy.dart';
import '../../core/widgets.dart';
import '../ai/insight_prefs.dart';
import '../categorize/llm_categorizer.dart';
import '../more/nse_market_screen.dart';

/// Plain-language answer to "what leaves my phone?".
///
/// The first part is fixed (it describes what the code does). The last part
/// reads the user's saved settings so it shows what is actually switched on.
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key, this.prefsLoader});

  /// Tests inject preferences; the app uses the shared instance.
  final Future<SharedPreferences> Function()? prefsLoader;

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  late final Future<SharedPreferences> _prefs =
      (widget.prefsLoader ?? SharedPreferences.getInstance)();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('privacy.title'))),
      body: ContentWidth(
        child: FutureBuilder<SharedPreferences>(
          future: _prefs,
          builder: (context, snap) {
            final prefs = snap.data;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Text(s.t('privacy.intro')),
                const SizedBox(height: 16),
                _card(context, Icons.phone_android_rounded,
                    s.t('privacy.stayTitle'), s.t('privacy.stayBody')),
                _card(context, Icons.block_rounded, s.t('privacy.neverTitle'),
                    s.t('privacy.neverBody')),
                _card(context, Icons.cloud_off_rounded,
                    s.t('privacy.backupTitle'), s.t('privacy.backupBody')),
                SectionHeader(s.t('privacy.optionalTitle')),
                const SizedBox(height: 8),
                if (prefs == null)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  _aiCategorize(context, s, prefs),
                  _aiInsights(context, s, prefs),
                  _nse(context, s, prefs),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _card(BuildContext context, IconData icon, String title, String body,
      {String? status, bool warn = false}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 8),
            Text(body),
            if (status != null) ...[
              const SizedBox(height: 8),
              Text(status,
                  style: TextStyle(
                      color: warn ? cs.error : cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      ),
    );
  }

  /// Status line for an address: where it points, and a warning when plain
  /// http would cross the internet.
  (String, bool) _addressStatus(AppStrings s, String? url) {
    if (url == null || url.isEmpty) return (s.t('privacy.notSetUp'), false);
    final uri = Uri.tryParse(url);
    final problem = uri == null ? 'invalid' : transportProblem(uri);
    if (problem != null) {
      return (s.f('privacy.insecure', {'url': url}), true);
    }
    return (s.f('privacy.sendsTo', {'url': url}), false);
  }

  Widget _aiCategorize(
      BuildContext context, AppStrings s, SharedPreferences prefs) {
    final url = prefs.getString('ai_proxy_endpoint');
    final (status, warn) = _addressStatus(s, url);
    return _card(context, Icons.label_outline_rounded, s.t('privacy.catTitle'),
        s.t('privacy.catBody'),
        status: status, warn: warn);
  }

  Widget _aiInsights(
      BuildContext context, AppStrings s, SharedPreferences prefs) {
    final on = prefs.getBool(InsightStore.optInKey) ?? false;
    final url = prefs.getString('ai_proxy_endpoint') ?? kProxyUrl;
    final (addr, warn) = _addressStatus(s, url);
    return _card(
      context,
      Icons.auto_awesome_rounded,
      s.t('privacy.insightsTitle'),
      s.t('privacy.insightsBody'),
      status: on ? '${s.t('privacy.on')} · $addr' : s.t('privacy.off'),
      warn: on && warn,
    );
  }

  Widget _nse(BuildContext context, AppStrings s, SharedPreferences prefs) {
    final url = prefs.getString(kNseFeedUrlKey) ?? kDefaultNseFeedUrl;
    final (status, warn) = _addressStatus(s, url);
    return _card(context, Icons.show_chart_rounded, s.t('privacy.nseTitle'),
        s.t('privacy.nseBody'),
        status: status, warn: warn);
  }
}
