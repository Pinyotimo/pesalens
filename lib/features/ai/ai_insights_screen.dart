import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/localization.dart';
import '../../core/styling.dart';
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
import 'period_summary_card.dart';
import '../../core/network_policy.dart';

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

  // Runs from initState, so it must not touch inherited widgets (the language
  // scope) before its first await.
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
      final s = AppStrings.of(context);
      setState(() {
        _ready = true;
        _loading = false;
        _error = _friendly(e, s);
      });
    }
  }

  AppDb get _db {
    final db = widget.db ?? _ownedDb;
    if (db == null) throw StateError('Database is not ready');
    return db;
  }

  Future<void> _load() async {
    final s = AppStrings.of(context);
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
        _error = _friendly(e, s);
        _loading = false;
      });
    }
  }

  List<Insight> get _visible =>
      _all.where((insight) => !_dismissed.contains(insight.id)).toList();

  String _friendly(Object e, AppStrings s) {
    if (e is InsightAiException) return e.message;
    if (e is StateError) return e.message;
    return s.f('aiInsights.loadError', {'error': '$e'});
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
    final s = AppStrings.of(context);
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(s.t('aiInsights.enableTitle')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('aiInsights.enableBody')),
              const SizedBox(height: 12),
              _DisclosureRow(
                icon: Icons.arrow_forward_rounded,
                title: s.t('aiInsights.sentTitle'),
                body: s.t('aiInsights.sentBody'),
              ),
              const SizedBox(height: 8),
              _DisclosureRow(
                icon: Icons.block_outlined,
                title: s.t('aiInsights.neverTitle'),
                body: s.t('aiInsights.neverBody'),
                muted: true,
              ),
              const SizedBox(height: 8),
              _DisclosureRow(
                icon: Icons.info_outline_rounded,
                title: s.t('aiInsights.card.notAdvice'),
                body: s.t('aiInsights.previewFirst'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            style: AppTouch.button,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(s.t('aiInsights.cancel')),
          ),
          FilledButton(
            style: AppTouch.button,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(s.t('aiInsights.enableAction')),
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
    _snack(s.t('aiInsights.enabledSnack'));
  }

  Future<void> _disableAi() async {
    final s = AppStrings.of(context);
    await _store.setOptIn(false);
    if (!mounted) return;
    setState(() {
      _optIn = false;
      _aiError = null;
    });
    _snack(s.t('aiInsights.disabledSnack'));
  }

  // --------------------------------------------------------------- AI request

  Future<({String endpoint, String secret})?> _authorizeAi() async {
    final s = AppStrings.of(context);
    if (!_optIn) {
      await _enableAi();
      if (!mounted || !_optIn) return null;
    }
    final secret = _secret.trim();
    if (secret.isEmpty) {
      _snack(s.t('aiInsights.noSecret'));
      return null;
    }
    return (endpoint: _endpoint, secret: secret);
  }

  Future<void> _askAi() async {
    final s = AppStrings.of(context);
    final result = _result;
    if (result == null) {
      _snack(s.t('aiInsights.noLoaded'));
      return;
    }
    final visible = _visible;
    if (visible.isEmpty) {
      _snack(s.t('aiInsights.noRewrite'));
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
      _snack(s.t('aiInsights.noSecret'));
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
    final s = AppStrings.of(context);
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
        s.f('aiInsights.aiApplied', {
          'count': '$count',
          'insight': count == 1 ? 'insight' : 'insights'
        }),
      );
    } catch (e) {
      if (!mounted) return;
      final message = e is InsightAiException ? e.message : '$e';
      setState(() {
        _aiError = message;
        _busy = false;
      });
      _snack(
        s.f('aiInsights.aiFailed', {'error': message}),
        duration: const Duration(seconds: 8),
      );
    }
  }

  // ------------------------------------------------------------- categorise

  Future<void> _categorise() async {
    final s = AppStrings.of(context);
    final secret = _secret.trim();
    if (secret.isEmpty) {
      _snack(s.t('aiInsights.noSecret'));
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
      _snack(s.f('aiInsights.applied', {'applied': '$applied'}));
      await _load();
    } catch (e) {
      if (!mounted) return;
      _snack(
        s.f('aiInsights.categoriseFailed', {'error': _friendly(e, s)}),
        duration: const Duration(seconds: 6),
      );
    } finally {
      if (mounted) setState(() => _categorising = false);
    }
  }

  // ------------------------------------------------------------- persistence

  Future<void> _saveEndpoint() async {
    final s = AppStrings.of(context);
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      _snack(s.t('aiInsights.noUrl'));
      return;
    }
    final parsed = Uri.tryParse(url);
    if (parsed == null ||
        (parsed.scheme != 'http' && parsed.scheme != 'https')) {
      _snack(s.t('aiInsights.invalidUrl'));
      return;
    }
    final problem = transportProblem(parsed);
    if (problem != null) {
      _snack(problem);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_endpointKey, url);
    if (!mounted) return;
    setState(() => _endpoint = url);
    _snack(s.t('aiInsights.urlSaved'));
  }

  Future<void> _saveSecret() async {
    final s = AppStrings.of(context);
    final secret = _secretController.text.trim();
    if (secret.isEmpty) {
      _snack(s.t('aiInsights.noSecretSave'));
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kAiProxySecretKey, secret);
    if (!mounted) return;
    setState(() => _secret = secret);
    _snack(s.t('aiInsights.secretSaved'));
  }

  Future<void> _dismiss(Insight insight) async {
    final s = AppStrings.of(context);
    await _store.dismiss(insight.id);
    if (!mounted) return;
    setState(() => _dismissed.add(insight.id));
    _snack(
      s.f('aiInsights.dismissed', {'title': insight.title}),
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
          label: s.t('aiInsights.undo'),
          onPressed: () => _undoDismiss(insight)),
    );
  }

  Future<void> _undoDismiss(Insight insight) async {
    await _store.undismiss(insight.id);
    if (!mounted) return;
    setState(() => _dismissed.remove(insight.id));
  }

  Future<void> _restoreAll() async {
    final s = AppStrings.of(context);
    await _store.clearDismissed();
    if (!mounted) return;
    setState(() => _dismissed = const {});
    _snack(s.t('aiInsights.restored'));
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
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('aiInsights.title')),
        actions: [
          IconButton(
            tooltip: s.t('aiInsights.refreshTooltip'),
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
    final s = AppStrings.of(context);
    final children = <Widget>[
      _statusCard(context, cs),
      if (_result != null) ...[
        const SizedBox(height: 12),
        PeriodSummaryCard(
          db: _db,
          now: _now,
          client: _client,
          revision: _result,
          authorize: _authorizeAi,
        ),
        const SizedBox(height: 12),
      ],
      if (_error != null) ...[
        const SizedBox(height: 12),
        _errorCard(context, cs),
        const SizedBox(height: 12),
      ],
      if (_loading && _all.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: LinearProgressIndicator(),
        ),
        const SizedBox(height: 12),
      ],
      if (insights.isNotEmpty) ...[
        SectionHeader(s.t('aiInsights.insights')),
        const SizedBox(height: 4),
        for (var i = 0; i < insights.length; i++) ...[
          FadeSlideIn(
              index: i,
              child: InsightCard(
                insight: insights[i],
                onDismiss: _busy ? null : () => _dismiss(insights[i]),
                onHelpful: _busy ? null : () => _react(insights[i], 'up'),
                onNotHelpful: _busy ? null : () => _react(insights[i], 'down'),
                reaction: _reactions[insights[i].id],
                busy: _busy,
              )),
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
            style: AppTouch.button,
            onPressed: _restoreAll,
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: Text(
              s.f('aiInsights.showDismissed', {
                'count': '${_dismissed.length}',
                'insight': _dismissed.length == 1 ? 'insight' : 'insights',
              }),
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
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    final aiCount = _visible.where((insight) => insight.aiGenerated).length;
    return FadeSlideIn(
      index: 0,
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconBadge(
                  icon: _optIn
                      ? Icons.auto_awesome_rounded
                      : Icons.lock_outline_rounded,
                  color: _optIn ? cs.primary : cs.onSurfaceVariant,
                  size: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.t('aiInsights.statusTitle'),
                        style: text.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          _StatusPill(
                            label: _optIn
                                ? s.t('aiInsights.on')
                                : s.t('aiInsights.off'),
                            color: _optIn ? cs.primary : cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _optIn
                                  ? s.t('aiInsights.statusOn')
                                  : s.t('aiInsights.statusOff'),
                              style: text.labelMedium
                                  ?.copyWith(color: cs.onSurfaceVariant),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _optIn
                  ? s.t('aiInsights.statusOnBody')
                  : s.t('aiInsights.statusOffBody'),
              style: text.bodySmall?.copyWith(height: 1.45),
            ),
            const SizedBox(height: 10),
            _PrivacyRow(
              icon: _optIn ? Icons.shield_outlined : Icons.lock_outline_rounded,
              text: _optIn
                  ? s.t('aiInsights.wordingOn')
                  : s.t('aiInsights.wordingOff'),
            ),
            if (_aiError != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warning(context).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.warning(context).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.cloud_off_rounded,
                        size: 18, color: AppColors.warning(context)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.f('aiInsights.aiUnavailable', {'error': _aiError!}),
                        style: text.bodySmall?.copyWith(
                          color: cs.onSurface,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s.t('aiInsights.aiErrorNext'),
                style: text.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
            if (aiCount > 0) ...[
              const SizedBox(height: 10),
              _AiUsageBanner(
                text: s.f('aiInsights.aiUses', {
                  'count': '$aiCount',
                  'insight': aiCount == 1 ? 'insight' : 'insights',
                }),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_optIn)
                  FilledButton.icon(
                    style: AppTouch.button,
                    onPressed: _busy ? null : _askAi,
                    icon: const Icon(Icons.auto_awesome_rounded),
                    label: Text(
                      _busy
                          ? s.t('aiInsights.busy')
                          : (_aiError == null
                              ? s.t('aiInsights.ask')
                              : s.t('aiInsights.retryAi')),
                    ),
                  )
                else
                  FilledButton.icon(
                    style: AppTouch.button,
                    onPressed: _busy ? null : _enableAi,
                    icon: const Icon(Icons.toggle_on_outlined),
                    label: Text(s.t('aiInsights.enable')),
                  ),
                if (_optIn)
                  TextButton(
                    style: AppTouch.button,
                    onPressed: _busy ? null : _disableAi,
                    child: Text(s.t('aiInsights.turnOff')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorCard(BuildContext context, ColorScheme cs) {
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    final error = AppColors.expense(context);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: error.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child:
                    Icon(Icons.error_outline_rounded, size: 22, color: error),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  s.t('aiInsights.loadFailed'),
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(_error!, style: text.bodySmall?.copyWith(height: 1.4)),
          const SizedBox(height: 6),
          Text(
            s.t('aiInsights.nothingSent'),
            style: text.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: AppTouch.button,
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(s.t('aiInsights.retry')),
          ),
        ],
      ),
    );
  }

  Widget _emptyOrDismissedCard(BuildContext context, ColorScheme cs) {
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    final allDismissed = _all.isNotEmpty && _visible.isEmpty;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              allDismissed
                  ? Icons.check_circle_outline_rounded
                  : Icons.insights_rounded,
              size: 32,
              color: cs.primary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            allDismissed
                ? s.t('aiInsights.allDismissed')
                : s.t('aiInsights.empty'),
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            allDismissed
                ? s.t('aiInsights.dismissedBody')
                : s.t('aiInsights.emptyBody'),
            style: text.bodySmall?.copyWith(height: 1.4),
          ),
          if (allDismissed) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: AppTouch.button,
                onPressed: _restoreAll,
                child: Text(s.t('aiInsights.showAll')),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _footnote(BuildContext context, ColorScheme cs) {
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded,
                size: 16, color: cs.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.t('aiInsights.footnote'),
                style: text.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingsCard(BuildContext context, ColorScheme cs) {
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    return SoftCard(
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(Icons.tune_rounded, color: cs.primary),
        title: Text(
          s.t('aiInsights.settingsTitle'),
          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          s.t('aiInsights.settingsSubtitle'),
          style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
        ),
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
                  title: Text(s.t('aiInsights.wording')),
                  subtitle: Text(
                    _optIn
                        ? s.t('aiInsights.wordingOn')
                        : s.t('aiInsights.wordingOff'),
                  ),
                ),
                const Divider(height: 24),
                Text(
                  s.t('aiInsights.endpoint'),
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
                        s.t('aiInsights.endpointHint'),
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      style: AppTouch.button,
                      onPressed: _saveEndpoint,
                      child: Text(s.t('aiInsights.saveUrl')),
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    style: AppTouch.button,
                    onPressed: () {
                      setState(() {
                        _urlController.text = kProxyUrl;
                        _endpoint = kProxyUrl;
                      });
                      unawaited(_saveEndpoint());
                    },
                    child: Text(s.t('aiInsights.useEmulator')),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  s.t('aiInsights.secret'),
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
                    labelText: s.t('aiInsights.savedSecret'),
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _secretVisible
                          ? s.t('aiInsights.hideSecret')
                          : s.t('aiInsights.showSecret'),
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
                        s.t('aiInsights.secretHint'),
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      style: AppTouch.button,
                      onPressed: _saveSecret,
                      child: Text(s.t('aiInsights.saveSecret')),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 24),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    style: AppTouch.button,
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
                          ? s.t('aiInsights.categorising')
                          : s.t('aiInsights.categorise'),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.t('aiInsights.categoriseHint'),
                  style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Small text pill ("On"/"Off") with a text label, never colour alone.
class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
      ),
    );
  }
}

/// Banner shown when at least one insight carries AI-generated wording.
class _AiUsageBanner extends StatelessWidget {
  final String text;

  const _AiUsageBanner({required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_rounded, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: cs.onSurface, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// One-line privacy explanation with an icon, used under the status header.
class _PrivacyRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _PrivacyRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: cs.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: cs.onSurfaceVariant, height: 1.35),
          ),
        ),
      ],
    );
  }
}

/// Banner shown when at least one insight carries AI-generated wording.

/// Titled disclosure line (icon + heading + body) for the opt-in dialog.
class _DisclosureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final bool muted;

  const _DisclosureRow({
    required this.icon,
    required this.title,
    required this.body,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: muted ? cs.onSurfaceVariant : cs.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style:
                      text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(body, style: text.bodySmall?.copyWith(height: 1.35)),
            ],
          ),
        ),
      ],
    );
  }
}
