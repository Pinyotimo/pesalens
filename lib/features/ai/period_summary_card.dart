import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../reports/report_service.dart';
import 'insight_ai.dart';
import 'insight_preview_dialog.dart';
import 'period_summary.dart';

const _periodKeys = {
  ReportPeriod.daily: 'reports.daily',
  ReportPeriod.weekly: 'reports.weekly',
  ReportPeriod.monthly: 'reports.monthly',
  ReportPeriod.quarterly: 'reports.quarterly',
  ReportPeriod.semiAnnual: 'reports.semiAnnual',
  ReportPeriod.annual: 'reports.annual',
};

/// What happened in a chosen day, week, month, quarter or year.
///
/// The local summary is always shown. The AI version follows the same rule as
/// insight wording: opt in, preview the exact request, then send.
class PeriodSummaryCard extends StatefulWidget {
  final AppDb db;
  final DateTime now;
  final http.Client client;

  /// Bumped by the screen whenever the underlying data was reloaded.
  final Object? revision;

  /// Makes sure AI is on (asking if needed) and returns the endpoint and
  /// secret to use, or null when nothing may be sent.
  final Future<({String endpoint, String secret})?> Function() authorize;

  const PeriodSummaryCard({
    super.key,
    required this.db,
    required this.now,
    required this.client,
    required this.authorize,
    this.revision,
  });

  @override
  State<PeriodSummaryCard> createState() => _PeriodSummaryCardState();
}

class _PeriodSummaryCardState extends State<PeriodSummaryCard>
    with AutomaticKeepAliveClientMixin {
  ReportPeriod _period = ReportPeriod.monthly;
  late DateTime _anchor = widget.now;

  ReportBundle? _bundle;
  List<TxRow> _rows = const [];
  String? _aiText;
  String? _error;
  bool _busy = false;

  /// Discards results that arrive after the period or data changed.
  int _generation = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PeriodSummaryCard old) {
    super.didUpdateWidget(old);
    if (!identical(old.revision, widget.revision)) _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    _aiText = null;
    _error = null;
    _busy = false;
    try {
      final bundle = await ReportService(widget.db).load(_period, _anchor);
      final rows = await widget.db.between(bundle.range.start,
          bundle.range.end.subtract(const Duration(milliseconds: 1)));
      if (!mounted || generation != _generation) return;
      setState(() {
        _bundle = bundle;
        _rows = rows;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() => _error = '$e');
    }
  }

  void _select(ReportPeriod period, DateTime anchor) {
    setState(() {
      _period = period;
      _anchor = anchor;
      _bundle = null;
    });
    _load();
  }

  Future<void> _ask() async {
    final bundle = _bundle;
    if (bundle == null || _rows.isEmpty) return;
    final generation = _generation;
    final access = await widget.authorize();
    if (access == null || !mounted || generation != _generation) return;

    final payload = InsightAiPayload.buildPeriod(
      period: _period,
      range: bundle.range,
      current: bundle.current,
      previous: bundle.previous,
      rows: _rows,
    );
    final endpoint = InsightAiClient.insightsEndpoint(access.endpoint);
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => InsightPreviewDialog(
        endpoint: endpoint,
        payload: payload,
        onSend: () => Navigator.of(context).pop(true),
      ),
    );
    if (confirmed != true || !mounted || generation != _generation) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await InsightAiClient(
        endpoint: endpoint,
        apiKey: access.secret,
        client: widget.client,
      ).send(payload);
      if (!mounted || generation != _generation) return;
      setState(() {
        _aiText = response.summary ?? response.wording.values.join('\n');
        _busy = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = '$e';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final bundle = _bundle;
    final range = rangeFor(_period, _anchor);
    final next = shift(_period, _anchor, 1);
    final hasNext = !rangeFor(_period, next).start.isAfter(widget.now);
    final body = text.bodySmall?.copyWith(height: 1.45);

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.t('periodSummary.title'),
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final entry in _periodKeys.entries)
                ChoiceChip(
                  label: Text(s.t(entry.value)),
                  selected: _period == entry.key,
                  onSelected: (_) => _select(entry.key, widget.now),
                ),
            ],
          ),
          Row(
            children: [
              IconButton(
                tooltip: s.t('reports.previous'),
                onPressed: () => _select(_period, shift(_period, _anchor, -1)),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  labelFor(_period, range),
                  textAlign: TextAlign.center,
                  style: text.titleSmall,
                ),
              ),
              IconButton(
                tooltip: s.t('reports.next'),
                onPressed: hasNext ? () => _select(_period, next) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          if (bundle == null && _error == null)
            const LinearProgressIndicator()
          else if (bundle != null)
            for (final line
                in periodSummaryLines(s, bundle.current, bundle.previous))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(line, style: body),
              ),
          if (_aiText != null) ...[
            const Divider(height: 20),
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 16, color: cs.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    s.t('periodSummary.aiLabel'),
                    style: text.labelSmall?.copyWith(color: cs.primary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SelectableText(_aiText!, style: body),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              s.f('aiInsights.aiFailed', {'error': _error!}),
              style: body?.copyWith(color: AppColors.warning(context)),
            ),
          ],
          if (_rows.isNotEmpty && bundle != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: AppTouch.button,
              onPressed: _busy ? null : _ask,
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: Text(
                  _busy ? s.t('aiInsights.busy') : s.t('periodSummary.ask')),
            ),
          ],
        ],
      ),
    );
  }
}
