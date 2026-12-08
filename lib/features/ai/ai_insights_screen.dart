import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/widgets.dart';
import '../../data/database.dart';
import '../categorize/llm_categorizer.dart';

/// Uses the existing proxy to categorise uncategorised payees in batches,
/// then shows what is still uncategorised.
class AiInsightsScreen extends StatefulWidget {
  final AppDb db;
  const AiInsightsScreen({super.key, required this.db});

  @override
  State<AiInsightsScreen> createState() => _AiInsightsScreenState();
}

class _AiInsightsScreenState extends State<AiInsightsScreen> {
  static const _kUrl = 'ai_proxy_endpoint';

  late final TextEditingController _controller = TextEditingController();
  List<String> _payees = [];
  String _endpoint = kProxyUrl;
  bool _loaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString(_kUrl) ?? kProxyUrl;
    _endpoint = url;
    _controller.text = url;
    await _reloadPayees();
  }

  Future<void> _reloadPayees() async {
    final payees = await widget.db.uncategorizedCounterparties();
    if (mounted) {
      setState(() {
        _payees = payees;
        _loaded = true;
      });
    }
  }

  Future<void> _saveEndpoint() async {
    final url = _controller.text.trim();
    if (url.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUrl, url);
    if (mounted) setState(() => _endpoint = url);
  }

  Future<void> _run() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('Asking the proxy…'),
          ],
        ),
      ),
    );

    setState(() => _busy = true);
    try {
      final applied =
          await LlmCategorizer(widget.db, endpoint: _endpoint).run();
      messenger.showSnackBar(
          SnackBar(content: Text('$applied payee(s) categorised')));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'AI run failed: $e\nCheck the proxy URL and that the proxy is running.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        if (navigator.canPop()) navigator.pop();
        setState(() {
          _busy = false;
        });
        await _reloadPayees();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('AI Insights')),
      body: ContentWidth(
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  FadeSlideIn(
                    index: 0,
                    child: SoftCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Proxy endpoint',
                              style: Theme.of(context).textTheme.titleSmall),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(
                              child: TextField(
                                controller: _controller,
                                keyboardType: TextInputType.url,
                                decoration: const InputDecoration(
                                  labelText: 'https://host:port/categorize',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Save',
                              icon: const Icon(Icons.save_outlined),
                              onPressed: _saveEndpoint,
                            ),
                          ]),
                          const SizedBox(height: 6),
                          Text(
                            'On an emulator the default is '
                            '10.0.2.2:3000; on a real phone use your PC\'s '
                            'LAN IP. The proxy must be running.',
                            style: TextStyle(
                                fontSize: 11.5, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FadeSlideIn(
                    index: 1,
                    child: SoftCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_payees.length} payees need a category',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'The proxy maps each payee to one of your '
                            'categories. Corrections you have already made '
                            'are never touched.',
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _busy ? null : _run,
                            icon: _busy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.auto_awesome_rounded),
                            label: Text(
                                _busy ? 'Categorising…' : 'Categorise with AI'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const SectionHeader('Uncategorised payees'),
                  const SizedBox(height: 8),
                  if (_payees.isEmpty)
                    const SoftCard(
                      child: Text(
                        'Nothing waiting. New payees from imports will appear here.',
                        style: TextStyle(fontSize: 13),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final p in _payees) Chip(label: Text(p)),
                      ],
                    ),
                  const SizedBox(height: 16),
                  const SoftCard(
                    child: Text(
                      'AI Insights batches the payees you have not corrected and '
                      'applies the result. Learned rules and locked transactions '
                      'keep priority, so your own choices always win.',
                      style: TextStyle(fontSize: 12.5, height: 1.35),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
