import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../categorize/llm_categorizer.dart';
import 'insight_ai.dart';
import 'insight_ai_apply.dart';
import 'insight_cards.dart';
import 'insight_engine.dart';
import 'insight_models.dart';
import 'insight_prefs.dart';
import 'insight_preview_dialog.dart';

/// AI Insights: local insights first, optional AI wording.
///
/// Contract for navigation:
/// * `AiInsightsScreen({Key? key, AppDb? db, http.Client? httpClient, DateTime? now})`
///   is constructible with no arguments. When [db] is omitted the screen opens
///   the app database itself and closes it on dispose; pass [db] when the
///   caller already owns the database (the More hub does).
/// * [httpClient] is an optional seam for tests or a pre-configured client; a
///   normal `http.Client` is created when omitted.
/// * [now] overrides "today" for deterministic reporting and tests.
/// * Local insight rules always run first and always render. The proxy is
///   contacted only when the user opts in, previews the exact JSON and sends.
///   Any network/HTTP failure leaves the local insights untouched and shows an
///   inline error; it never throws out of the widget.
class AiInsightsScreen extends StatefulWidget {
  final AppDb? db;
  final http.Client? httpClient;
  final DateTime? now;

  const AiInsightsScreen({super.key, this.db, this.httpClient, this.now});

  @override
  State<AiInsightsScreen> createState() => _AiInsightsScreenState();
}

class _AiInsightsScreenState extends State<AiInsightsScreen> {
  static const _endpointKey = 'ai_proxy_endpoint';

  late InsightStore _store;
  late final http.Client _client = widget.httpClient ?? http.Client();
  late final bool _ownsClient = widget.httpClient == null;

  late DateTime _now;
  AppDb? _ownedDb;

  InsightResult? _result;
  List<Insight> _all = const [];
  Set<String> _dismissed = const {};
  Map<String, String> _reactions = const {};

  bool _ready = false;
  bool _loading = true;
  bool _busy = false;
  bool _categorising = false;
  String? _error;
  String? _aiError;
  bool _optIn = false;

  String _endpoint = kProxyUrl;
  String _secret = '';
  bool _secretVisible = false;

  late final TextEditingController _urlController = TextEditingController();
  late final TextEditingController _secretController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _now = widget.now ?? DateTime.now();
    _bootstrap();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _secretController.dispose();
    if (_ownsClient) _client.close();
    _ownedDb?.close();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      _store = await InsightStore.open();
      final prefs = await SharedPreferences.getInstance();
      _endpoint = prefs.getString(_endpointKey) ?? kProxyUrl;
      _secret = prefs.getString(kAiProxySecretKey) ?? '';
      _urlController.text = _endpoint;
      _secretController.text = _secret;
      _optIn = _store.optIn;
      _dismissed = _store.dismissed;
      _reactions = _store.reactions;
      _ownedDb = widget.db == null ? AppDb() : null;
      _ready = true;
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ready = true;
        _loading = false;
        _error = _friendly(e);
      });
    }
  }

  AppDb get _db {
    final db = widget.db ?? _ownedDb;
    if (db == null) throw StateError('Database is not ready');
    return db;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await InsightEngine(db: _db, now: _now).computeResult();
      if (!mounted) return;
      setState(() {
        _result = result;
        _all = result.insights;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _friendly(e);
        _loading = false;
      });
    }
  }

  List<Insight> get _visible =>
      _all.where((insight) => !_dismissed.contains(insight.id)).toList();

  String _friendly(Object e) {
    if (e is InsightAiException) return e.message;
    if (e is StateError) return e.message;
    return 'Could not load insights: $e';
  }

  void _snack(
    String message, {
    Duration duration = const Duration(seconds: 4),
    SnackBarAction? action,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: duration, action: action),
      );
  }

  // ------------------------------------------------------------------ opt-in

  Future<void> _enableAi() async {
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Turn on AI insights?'),
        content: const SingleChildScrollView(
          child: Text(
            'AI insights first compute everything on this device. If you ask '
            'for AI wording, this app sends the current month\'s totals and '
            'each transaction\'s date, type, amount, fee, payee, category and '
            'bucket to your AI proxy.\n\n'
            'It does not send transaction codes, balances, raw SMS text or '
            'your notes. Other months are not sent. The proxy is authenticated '
            'with the x-ai-key secret saved on this device.\n\n'
            'You can turn AI off at any time; local insights keep working '
            'with no network at all.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Turn on AI insights'),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    await _store.setOptIn(true);
    if (!mounted) return;
    setState(() {
      _optIn = true;
      _aiError = null;
    });
    _snack(
        'AI insights on. Nothing is sent until you ask and approve the preview.');
  }

  Future<void> _disableAi() async {
    await _store.setOptIn(false);
    if (!mounted) return;
    setState(() {
      _optIn = false;
      _aiError = null;
    });
    _snack('AI wording turned off. Local insights keep working.');
  }

  // --------------------------------------------------------------- AI request

  Future<void> _askAi() async {
    final result = _result;
    if (result == null) {
      _snack('No insights are loaded yet. Try refresh.');
      return;
    }
    final visible = _visible;
    if (visible.isEmpty) {
      _snack('There are no insights to rewrite right now.');
      return;
    }
    if (!_optIn) {
      await _enableAi();
      if (!mounted) return;
      if (!_optIn) return;
    }
    if (!mounted) return;
    final secret = _secret.trim();
    if (secret.isEmpty) {
      _snack('Add the AI proxy secret in AI proxy & secrets first.');
      return;
    }

    final payload = InsightAiPayload.build(
      now: result.now,
      rows: result.monthRows,
      insights: visible,
    );
    final aiEndpoint = InsightAiClient.insightsEndpoint(_endpoint);
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => InsightPreviewDialog(
        endpoint: aiEndpoint,
        payload: payload,
        onSend: () => Navigator.of(context).pop(true),
      ),
    );
    if (confirmed != true) return;
    await _sendPayload(payload, aiEndpoint);
  }

  Future<void> _sendPayload(
    Map<String, dynamic> payload,
    String aiEndpoint,
  ) async {
    setState(() => _busy = true);
    try {
      final client = InsightAiClient(
        endpoint: aiEndpoint,
        apiKey: _secret.trim(),
        client: _client,
      );
      final response = await client.send(payload);
      if (!mounted) return;

      final target = _visible;
      final rewritten = applyAiRewrites(target, response);
      final updated = [..._all];
      for (final insight in rewritten) {
        final index = updated.indexWhere((item) => item.id == insight.id);
        if (index >= 0) updated[index] = insight;
      }
      if (!mounted) return;
      setState(() {
        _all = updated;
        _aiError = null;
        _busy = false;
      });
      final count = rewritten.where((insight) => insight.aiGenerated).length;
      _snack(
          'AI wording applied to $count ${count == 1 ? 'insight' : 'insights'}.');
    } catch (e) {
      if (!mounted) return;
      final message = e is InsightAiException ? e.message : '$e';
      setState(() {
        _aiError = message;
        _busy = false;
      });
      _snack(
        'AI wording unavailable: $message',
        duration: const Duration(seconds: 8),
      );
    }
  }

  // ------------------------------------------------------------- categorise

  Future<void> _categorise() async {
    final secret = _secret.trim();
    if (secret.isEmpty) {
      _snack('Add the AI proxy secret in AI proxy & secrets first.');
      return;
    }
    setState(() => _categorising = true);
    try {
      final applied = await LlmCategorizer(
        _db,
        endpoint: _endpoint,
        apiKey: secret,
        client: _client,
      ).run();
      if (!mounted) return;
      _snack('$applied payee(s) categorised.');
      await _load();
    } catch (e) {
      if (!mounted) return;
      _snack(
        'Categorisation failed: ${_friendly(e)}',
        duration: const Duration(seconds: 6),
      );
    } finally {
      if (mounted) setState(() => _categorising = false);
    }
  }

  // ------------------------------------------------------------- persistence

  Future<void> _saveEndpoint() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      _snack('Enter a proxy URL first.');
      return;
    }
    final parsed = Uri.tryParse(url);
    if (parsed == null ||
        (parsed.scheme != 'http' && parsed.scheme != 'https')) {
      _snack('Enter a full http:// or https:// URL.');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_endpointKey, url);
    if (!mounted) return;
    setState(() => _endpoint = url);
    _snack('Proxy URL saved.');
  }

  Future<void> _saveSecret() async {
    final secret = _secretController.text.trim();
    if (secret.isEmpty) {
      _snack('Enter the x-ai-key secret first.');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kAiProxySecretKey, secret);
    if (!mounted) return;
    setState(() => _secret = secret);
    _snack('Secret saved on this device.');
  }

  Future<void> _dismiss(Insight insight) async {
    await _store.dismiss(insight.id);
    if (!mounted) return;
    setState(() => _dismissed.add(insight.id));
    _snack(
      'Dismissed “${insight.title}”.',
      duration: const Duration(seconds: 6),
      action:
          SnackBarAction(label: 'Undo', onPressed: () => _undoDismiss(insight)),
    );
  }

  Future<void> _undoDismiss(Insight insight) async {
    await _store.undismiss(insight.id);
    if (!mounted) return;
    setState(() => _dismissed.remove(insight.id));
  }

  Future<void> _restoreAll() async {
    await _store.clearDismissed();
    if (!mounted) return;
    setState(() => _dismissed = const {});
    _snack('All insights shown again.');
  }

  void _react(Insight insight, String value) {
    final next = _reactions[insight.id] == value ? null : value;
    setState(() {
      if (next == null) {
        _reactions.remove(insight.id);
      } else {
        _reactions[insight.id] = next;
      }
    });
    unawaited(_store.setReaction(insight.id, next));
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Insights'),
        actions: [
          IconButton(
            tooltip: 'Refresh insights',
            onPressed: _loading || _busy ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ContentWidth(
        child: _ready
            ? _buildList(context, cs, _visible)
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }

  Widget _buildList(
      BuildContext context, ColorScheme cs, List<Insight> insights) {
    final children = <Widget>[
      _statusCard(context, cs),
      if (_error != null) ...[
        const SizedBox(height: 12),
        _errorCard(context, cs),
        const SizedBox(height: 12),
      ],
      if (_loading && _all.isNotEmpty) ...[
        const LinearProgressIndicator(),
        const SizedBox(height: 12),
      ],
      if (insights.isNotEmpty) ...[
        const SectionHeader('Insights'),
        const SizedBox(height: 8),
        for (final insight in insights) ...[
          InsightCard(
            insight: insight,
            onDismiss: _busy ? null : () => _dismiss(insight),
            onHelpful: _busy ? null : () => _react(insight, 'up'),
            onNotHelpful: _busy ? null : () => _react(insight, 'down'),
            reaction: _reactions[insight.id],
            busy: _busy,
          ),
          const SizedBox(height: 12),
        ],
        _footnote(context, cs),
      ] else if (!_loading) ...[
        _emptyOrDismissedCard(context, cs),
        const SizedBox(height: 12),
        _footnote(context, cs),
      ],
      if (_dismissed.isNotEmpty && insights.isNotEmpty) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _restoreAll,
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: Text(
              'Show ${_dismissed.length} dismissed '
              '${_dismissed.length == 1 ? 'insight' : 'insights'}',
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
      _settingsCard(context, cs),
      const SizedBox(height: 24),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: children,
    );
  }

  Widget _statusCard(BuildContext context, ColorScheme cs) {
    final aiCount = _visible.where((insight) => insight.aiGenerated).length;
    return FadeSlideIn(
      index: 0,
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(
                  icon: _optIn
                      ? Icons.auto_awesome_rounded
                      : Icons.lock_outline_rounded,
                  color: _optIn ? cs.primary : cs.onSurfaceVariant,
                  size: 42,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AI insights',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _optIn
                            ? 'Local insights first · AI wording opt-in'
                            : 'Local insights · AI wording off',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _optIn
                  ? 'Everything here is computed on this device. When you ask '
                      'for AI wording, the current month totals and each '
                      'transaction\'s date, type, amount, fee, payee, category '
                      'and bucket go to your AI proxy — only after you preview '
                      'and approve the exact request.'
                  : 'Everything here is computed on this device. AI wording is '
                      'opt-in: nothing is sent to a proxy until you turn it on '
                      'and approve a request. Insights are information, not '
                      'financial advice.',
              style:
                  Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.4),
            ),
            if (_aiError != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warning(context).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'AI wording is unavailable: $_aiError\n'
                  'Local insights are unchanged.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.warning(context)),
                ),
              ),
            ],
            if (aiCount > 0) ...[
              const SizedBox(height: 10),
              Text(
                '$aiCount ${aiCount == 1 ? 'insight uses' : 'insights use'} '
                'AI-generated wording, labelled here and not financial advice.',
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: cs.primary),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_optIn)
                  FilledButton.icon(
                    onPressed: _busy ? null : _askAi,
                    icon: const Icon(Icons.auto_awesome_rounded),
                    label: Text(
                      _busy
                          ? 'Sending…'
                          : (_aiError == null
                              ? 'Ask AI to rewrite'
                              : 'Try AI wording again'),
                    ),
                  )
                else
                  FilledButton.icon(
                    onPressed: _busy ? null : _enableAi,
                    icon: const Icon(Icons.toggle_on_outlined),
                    label: const Text('Enable AI insights'),
                  ),
                if (_optIn)
                  TextButton(
                    onPressed: _busy ? null : _disableAi,
                    child: const Text('Turn AI off'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorCard(BuildContext context, ColorScheme cs) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline_rounded,
                  color: AppColors.expense(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Could not load local insights',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(_error!, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _emptyOrDismissedCard(BuildContext context, ColorScheme cs) {
    final allDismissed = _all.isNotEmpty && _visible.isEmpty;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            allDismissed
                ? Icons.check_circle_outline_rounded
                : Icons.insights_rounded,
            size: 36,
            color: cs.primary,
          ),
          const SizedBox(height: 10),
          Text(
            allDismissed ? 'All insights dismissed' : 'No insights yet',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            allDismissed
                ? 'Your insights are saved on this device. Show them again to '
                    'bring the full list back.'
                : 'Add M-Pesa transactions or set a category budget and this '
                    'screen will compute local insights here.',
            style:
                Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
          ),
          if (allDismissed)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _restoreAll,
                child: const Text('Show all insights'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _footnote(BuildContext context, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      child: Text(
        'Local insights use rules on this device (budgets, history, recurring '
        'charges and fees). AI wording only rewrites text and never changes '
        'amounts, categories or decisions. AI-generated content is labelled '
        'and is not financial advice.',
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(color: cs.onSurfaceVariant, height: 1.4),
      ),
    );
  }

  Widget _settingsCard(BuildContext context, ColorScheme cs) {
    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(
        'AI proxy & secrets',
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      subtitle: const Text('Endpoint, x-ai-key secret and categorisation'),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 12, right: 12, bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _optIn,
                onChanged: _busy
                    ? null
                    : (value) => value ? _enableAi() : _disableAi(),
                title: const Text('AI wording'),
                subtitle: Text(
                  _optIn
                      ? 'On. Nothing is sent until you ask and approve the preview.'
                      : 'Off. Local insights only; nothing leaves this device.',
                ),
              ),
              const Divider(height: 24),
              Text(
                'Proxy endpoint',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _urlController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'https://host:port/categorize',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'The default works on an emulator (10.0.2.2). On a real '
                      'phone use your PC\'s LAN IP.',
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: _saveEndpoint,
                    child: const Text('Save URL'),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () {
                    setState(() {
                      _urlController.text = kProxyUrl;
                      _endpoint = kProxyUrl;
                    });
                    unawaited(_saveEndpoint());
                  },
                  child: const Text('Use emulator default'),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'x-ai-key secret',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _secretController,
                obscureText: !_secretVisible,
                decoration: InputDecoration(
                  labelText: 'Saved secret',
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _secretVisible ? 'Hide secret' : 'Show secret',
                    icon: Icon(_secretVisible
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded),
                    onPressed: () =>
                        setState(() => _secretVisible = !_secretVisible),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Must match AI_PROXY_SECRET on the proxy. Stored on this '
                      'device only; the preview never shows the secret.',
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: _saveSecret,
                    child: const Text('Save secret'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 24),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: _categorising ? null : _categorise,
                  icon: _categorising
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.smart_toy_outlined),
                  label: Text(
                    _categorising
                        ? 'Categorising…'
                        : 'Categorise uncategorised payees',
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Batches the payees you have not corrected with the existing '
                'proxy. Your own categories, learned rules and locked '
                'transactions keep priority.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
