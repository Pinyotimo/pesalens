import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/widgets.dart';

/// Persisted notification preferences. The actual scheduling lives behind the
/// same keys so a local-notifications pass can pick them up unchanged.
class NotificationsSettingsScreen extends StatefulWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  State<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends State<NotificationsSettingsScreen> {
  static const _kBudget80 = 'alerts_budget_80';
  static const _kBudget100 = 'alerts_budget_100';
  static const _kWeekly = 'alerts_weekly_summary';
  static const _kNse = 'alerts_nse_prices';

  bool _budget80 = true;
  bool _budget100 = true;
  bool _weekly = true;
  bool _nse = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _budget80 = p.getBool(_kBudget80) ?? true;
      _budget100 = p.getBool(_kBudget100) ?? true;
      _weekly = p.getBool(_kWeekly) ?? true;
      _nse = p.getBool(_kNse) ?? false;
      _loaded = true;
    });
  }

  Future<void> _put(String key, bool value) =>
      SharedPreferences.getInstance().then((p) => p.setBool(key, value));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ContentWidth(
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  FadeSlideIn(
                    index: 0,
                    child: SoftCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Alerts',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 4),
                          Text(
                            'Saved on this device. Budget alerts are checked '
                            'when the app opens.',
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Budget at 80%'),
                    subtitle: const Text('Warn before a category is over'),
                    value: _budget80,
                    onChanged: (v) {
                      setState(() => _budget80 = v);
                      _put(_kBudget80, v);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Budget at 100%'),
                    subtitle: const Text('Alert when a category is exceeded'),
                    value: _budget100,
                    onChanged: (v) {
                      setState(() => _budget100 = v);
                      _put(_kBudget100, v);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Weekly spending summary'),
                    subtitle: const Text('A recap every Monday'),
                    value: _weekly,
                    onChanged: (v) {
                      setState(() => _weekly = v);
                      _put(_kWeekly, v);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('NSE price & dividends'),
                    subtitle: const Text('Watchout moves and dividend dates'),
                    value: _nse,
                    onChanged: (v) {
                      setState(() => _nse = v);
                      _put(_kNse, v);
                    },
                  ),
                  const SizedBox(height: 8),
                  const SectionHeader('Coming next'),
                  const SoftCard(
                    child: Text(
                      'Local notifications are not wired up yet; these toggles '
                      'remember your choices and will be honoured when scheduling '
                      'is added.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
