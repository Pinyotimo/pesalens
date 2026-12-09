import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/format.dart';
import '../../core/market_status.dart';
import '../../core/models/nse_quote.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';

/// SharedPreferences key holding the JSON feed URL.
const kNseFeedUrlKey = 'nse_feed_url';

/// Optional proxy key, sent as `x-api-key` when set.
const kNseApiKeyKey = 'nse_api_key';

/// Local proxy (proxy/server.js listens on port 3000). Replace with a static
/// JSON URL (e.g. the repo's `data` branch or Pages) for a hosted feed.
const kDefaultNseFeedUrl = 'http://10.0.2.2:3000/api/nse';

/// Poll cadence while the exchange is open; quotes do not move when it is closed.
const kNsePollInterval = Duration(seconds: 60);
const kNseIdlePollInterval = Duration(minutes: 5);

/// Cached quotes older than this are shown with a stale warning.
const kNseStaleWhileOpen = Duration(minutes: 15);
const kNseStaleWhenClosed = Duration(hours: 24);

const kNseDisclaimer =
    'Delayed, informational data — not real-time and not investment advice.';

/// Fetches the raw feed body. Injected so tests need no network.
typedef NseQuoteFetcher = Future<String> Function(Uri uri, String apiKey);

/// Default implementation: GET the feed, optionally with the stored proxy key.
Future<String> httpNseQuoteFetcher(Uri uri, String apiKey) async {
  final response = await http.get(
    uri,
    headers: {
      'accept': 'application/json',
      if (apiKey.isNotEmpty) 'x-api-key': apiKey,
    },
  ).timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) {
    final detail = response.body.trim().replaceAll(RegExp(r'\s+'), ' ');
    final reason = switch (response.statusCode) {
      401 =>
        'unauthorized — check that the Proxy API key matches PROXY_API_KEY',
      503 => detail.isEmpty ? 'unavailable' : detail,
      _ => detail,
    };
    throw StateError(
      'NSE feed responded ${response.statusCode}'
      '${reason.isEmpty ? '' : ': ${reason.substring(0, 300)}'}',
    );
  }
  return response.body;
}

/// A parsed feed: quotes plus when the feed was produced and where it came from.
class NseFeedPayload {
  const NseFeedPayload({
    required this.quotes,
    this.updatedAt,
    this.source = 'unknown',
    this.disclaimer,
  });

  final List<NseQuote> quotes;
  final DateTime? updatedAt;
  final String source;
  final String? disclaimer;

  bool get isSample => source == 'sample';
  bool get isSandbox => source.contains('sandbox');

  /// Parses either a bare JSON array or `{ "quotes": [...], "updatedAt": ... }`.
  /// Throws [FormatException] when the body is not JSON or carries no quote list.
  factory NseFeedPayload.parse(String body) {
    final decoded = jsonDecode(body);
    final Map<String, dynamic>? root =
        decoded is Map<String, dynamic> ? decoded : null;
    final Object? raw = root?['quotes'] ?? (decoded is List ? decoded : null);
    if (raw == null) {
      throw const FormatException('NSE feed has no "quotes" list');
    }
    if (raw is! List) {
      throw const FormatException('NSE feed "quotes" must be a list');
    }

    final quotes = <NseQuote>[];
    for (final item in raw) {
      final quote = _quoteFromJson(item);
      if (quote != null) quotes.add(quote);
    }

    return NseFeedPayload(
      quotes: quotes,
      updatedAt: _parseDate(root?['updatedAt']) ?? _latestQuoteTime(quotes),
      source: (root?['source'] ?? 'unknown').toString(),
      disclaimer: root?['disclaimer']?.toString(),
    );
  }
}

NseQuote? _quoteFromJson(Object? item) {
  if (item is! Map) return null;
  final symbol =
      (item['symbol'] ?? item['ticker'] ?? '').toString().trim().toUpperCase();
  if (symbol.isEmpty) return null;
  final price = _asDouble(item['price']);
  if (price == null) return null;
  return NseQuote(
    symbol: symbol,
    name: (item['name'] ?? symbol).toString(),
    price: price,
    change: _asDouble(item['change']) ?? 0,
    changePercent: _asDouble(item['changePercent']) ?? 0,
    volume: _asInt(item['volume']),
    dividendYield: _asDouble(item['dividendYield']) ?? 0,
    updatedAt: _parseDate(item['updatedAt']) ?? DateTime.now(),
  );
}

double? _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

int? _asInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

DateTime? _parseDate(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value.toUtc();
  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true);
  }
  if (value is String) {
    return DateTime.tryParse(value.trim())?.toUtc();
  }
  return null;
}

DateTime? _latestQuoteTime(List<NseQuote> quotes) {
  if (quotes.isEmpty) return null;
  var latest = quotes.first.updatedAt;
  for (final quote in quotes) {
    if (quote.updatedAt.isAfter(latest)) latest = quote.updatedAt;
  }
  return latest;
}

/// What the screen should show given the cache and the last fetch attempt.
enum NseFeedState { loading, live, stale, offline, empty }

/// Pure state decision: network errors, cache age and market hours only.
NseFeedState classifyFeed({
  required List<NseTicker> cached,
  required DateTime? lastGoodAt,
  required Object? error,
  required bool hasAttempted,
  required bool isFetching,
  required DateTime now,
}) {
  if (cached.isEmpty) {
    if (!hasAttempted || isFetching) return NseFeedState.loading;
    return error == null ? NseFeedState.empty : NseFeedState.offline;
  }
  if (error != null) return NseFeedState.offline;
  final limit = isMarketOpen(now) ? kNseStaleWhileOpen : kNseStaleWhenClosed;
  final age = lastGoodAt == null ? Duration.zero : now.difference(lastGoodAt);
  return age > limit ? NseFeedState.stale : NseFeedState.live;
}

/// Read-only watchlist fed by the JSON endpoint and cached in [AppDb].
class NseMarketScreen extends StatefulWidget {
  final AppDb db;

  /// Injected HTTP layer; defaults to the real feed request (tests pass one).
  final NseQuoteFetcher? fetcher;

  /// Poll override; defaults to 60s while the market is open, 5 minutes when
  /// closed. Tests pass a short interval to observe polling.
  final Duration? pollInterval;

  const NseMarketScreen({
    super.key,
    required this.db,
    this.fetcher,
    this.pollInterval,
  });

  @override
  State<NseMarketScreen> createState() => _NseMarketScreenState();
}

class _NseMarketScreenState extends State<NseMarketScreen> {
  late NseQuoteFetcher _fetcher;

  List<NseTicker> _tickers = <NseTicker>[];
  DateTime? _lastGoodAt;
  bool _sample = false;
  bool _sandbox = false;
  String? _feedDisclaimer;
  Object? _error;
  bool _attempted = false;
  bool _fetching = false;

  late final TextEditingController _urlController;
  late final TextEditingController _keyController;
  String _url = kDefaultNseFeedUrl;
  String _apiKey = '';
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _fetcher = widget.fetcher ?? httpNseQuoteFetcher;
    _urlController = TextEditingController(text: _url);
    _keyController = TextEditingController();
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _urlController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    await _loadSettings();
    await _loadCache();
    await _refresh();
    _armPoll();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _url = prefs.getString(kNseFeedUrlKey) ?? kDefaultNseFeedUrl;
      _apiKey = prefs.getString(kNseApiKeyKey) ?? '';
    } catch (_) {
      // Preferences unavailable (e.g. a bare test host): use the default feed
      // and ignore saves rather than crashing the screen.
      _url = kDefaultNseFeedUrl;
      _apiKey = '';
    }
    _urlController.text = _url;
    _keyController.text = _apiKey;
  }

  Future<void> _loadCache() async {
    final rows = await widget.db.tickers();
    if (!mounted) return;
    setState(() {
      _tickers = rows;
      _lastGoodAt ??= _latestTickerTime(rows);
    });
  }

  DateTime? _latestTickerTime(List<NseTicker> tickers) {
    if (tickers.isEmpty) return null;
    var latest = tickers.first.updatedAt;
    for (final ticker in tickers) {
      if (ticker.updatedAt.isAfter(latest)) latest = ticker.updatedAt;
    }
    return latest;
  }

  /// Fetches the feed, replaces the cached book and surfaces failures without
  /// wiping good data: a failed refresh keeps the previous quotes on screen.
  Future<void> _refresh() async {
    if (_fetching) return;
    setState(() => _fetching = true);
    _attempted = true;
    try {
      final body = await _fetcher(Uri.parse(_url), _apiKey);
      final payload = NseFeedPayload.parse(body);
      if (payload.quotes.isEmpty) {
        // An empty but successful feed is not evidence of freshness.
        throw StateError('Feed returned no quotes');
      }
      await widget.db.replaceTickers(payload.quotes);
      final rows = await widget.db.tickers();
      if (!mounted) return;
      setState(() {
        _tickers = rows;
        _lastGoodAt = payload.updatedAt ?? DateTime.now();
        _sample = payload.isSample;
        _sandbox = payload.isSandbox;
        _feedDisclaimer = payload.disclaimer;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  Future<void> _saveSettings({bool refresh = true}) async {
    final url = _urlController.text.trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      _showMessage('Enter a valid http(s) feed URL.');
      return;
    }
    _url = uri.toString();
    _apiKey = _keyController.text.trim();
    _urlController.text = _url;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kNseFeedUrlKey, _url);
      if (_apiKey.isEmpty) {
        await prefs.remove(kNseApiKeyKey);
      } else {
        await prefs.setString(kNseApiKeyKey, _apiKey);
      }
    } catch (_) {
      // Ignore: the edited URL still applies to this session.
    }
    if (mounted) {
      setState(() {});
      _showMessage('Feed updated.');
    }
    if (refresh) await _refresh();
  }

  void _resetFeed() {
    _urlController.text = kDefaultNseFeedUrl;
    _keyController.text = '';
    unawaited(_saveSettings());
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _armPoll() {
    _poll?.cancel();
    final interval = widget.pollInterval ??
        (isMarketOpen() ? kNsePollInterval : kNseIdlePollInterval);
    _poll = Timer(interval, () {
      _refresh().whenComplete(() {
        if (mounted) _armPoll();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = classifyFeed(
      cached: _tickers,
      lastGoodAt: _lastGoodAt,
      error: _error,
      hasAttempted: _attempted,
      isFetching: _fetching,
      now: DateTime.now(),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('NSE Market Watch'),
        actions: [
          IconButton(
            onPressed: _fetching ? null : () => unawaited(_refresh()),
            icon: Icon(_fetching ? Icons.sync_rounded : Icons.refresh_rounded),
            tooltip: _fetching ? 'Refreshing…' : 'Refresh quotes',
          ),
        ],
      ),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            FadeSlideIn(index: 0, child: _statusCard(context, state)),
            if (state == NseFeedState.stale ||
                state == NseFeedState.offline) ...[
              const SizedBox(height: 12),
              _Banner(
                icon: Icons.cloud_off_rounded,
                color: AppColors.warning(context),
                message: state == NseFeedState.offline
                    ? _offlineMessage()
                    : _staleMessage(),
              ),
            ],
            const SizedBox(height: 16),
            FadeSlideIn(index: 1, child: _feedCard(context)),
            const SizedBox(height: 16),
            SectionHeader('Quotes', action: '${_tickers.length} tickers'),
            if (_tickers.isEmpty)
              EmptyState(
                icon: state == NseFeedState.offline
                    ? Icons.wifi_off_rounded
                    : Icons.signal_cellular_off_rounded,
                title: state == NseFeedState.offline
                    ? 'No cached quotes'
                    : 'Waiting for quotes',
                message: state == NseFeedState.offline
                    ? 'The feed could not be reached and nothing is cached yet. '
                        'Check the URL (and proxy key) below, then refresh.'
                    : 'Quotes appear here after the first successful fetch from '
                        'the NSE feed.',
              )
            else
              for (final ticker in _tickers) ...[
                _QuoteRow(ticker: ticker),
                const SizedBox(height: 8),
              ],
            const SizedBox(height: 16),
            _Disclaimer(text: _feedDisclaimer ?? kNseDisclaimer),
          ],
        ),
      ),
    );
  }

  String _offlineMessage() {
    final detail = _error?.toString() ?? 'the request failed';
    return _tickers.isEmpty
        ? 'Offline — $detail. No quotes are cached yet. Check the URL and any '
            'proxy key below, then refresh.'
        : 'Offline — $detail. Showing the last cached quotes; check the URL '
            'and any proxy key, then refresh.';
  }

  String _staleMessage() {
    final age = _lastGoodAt == null ? 'unknown' : _relative(_lastGoodAt!);
    return 'Stale — the last successful refresh was $age ago. Quotes update '
        'when the feed responds.';
  }

  Widget _statusCard(BuildContext context, NseFeedState state) {
    final cs = Theme.of(context).colorScheme;
    final open = isMarketOpen();
    final stateColor = switch (state) {
      NseFeedState.live => AppColors.income(context),
      NseFeedState.stale => AppColors.warning(context),
      NseFeedState.offline => cs.error,
      NseFeedState.empty || NseFeedState.loading => cs.onSurfaceVariant,
    };
    final stateLabel = switch (state) {
      NseFeedState.live => 'LIVE',
      NseFeedState.stale => 'STALE',
      NseFeedState.offline => 'OFFLINE',
      NseFeedState.empty => 'EMPTY',
      NseFeedState.loading => 'LOADING',
    };

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                open
                    ? Icons.candlestick_chart_rounded
                    : Icons.lock_clock_rounded,
                color: open ? AppColors.income(context) : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      open ? 'Market is open' : 'Market is closed',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '9:00 AM – 3:00 PM EAT, weekdays',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              _Pill(
                label: open ? 'OPEN' : 'CLOSED',
                color: open ? AppColors.income(context) : cs.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              _Pill(label: stateLabel, color: stateColor),
              if (_sandbox) ...[
                const SizedBox(width: 8),
                _Pill(label: 'Sandbox data', color: AppColors.warning(context)),
              ],
              if (_sample) ...[
                const SizedBox(width: 8),
                _Pill(label: 'Sample data', color: AppColors.warning(context)),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _lastGoodAt == null
                      ? (state == NseFeedState.loading
                          ? 'Waiting for the first fetch…'
                          : 'No feed data yet')
                      : 'Updated ${_eatTime(_lastGoodAt!)} · '
                          '${_relative(_lastGoodAt!)}',
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _feedCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Feed', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'JSON URL polled while this screen is open. Defaults to the local '
            'proxy on port 3000; use a static JSON URL (data branch or Pages) '
            'for a hosted feed. On a physical phone use your PC LAN IP '
            '(for example http://192.168.1.10:3000/api/nse), not the emulator '
            'address.',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _urlController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Quotes URL',
              hintText: 'https://host/nse.json',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _keyController,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Proxy API key (optional)',
              hintText: 'Only if the proxy requires one',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton(
                onPressed: _fetching ? null : () => unawaited(_saveSettings()),
                child: const Text('Save & refresh'),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: _fetching ? null : _resetFeed,
                child: const Text('Use default'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Quotes refresh every 60 seconds while the market is open, then '
            'every 5 minutes when closed. This screen only reads the feed.',
            style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _QuoteRow extends StatelessWidget {
  const _QuoteRow({required this.ticker});

  final NseTicker ticker;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final change = ticker.change;
    final up = (change ?? 0) >= 0;
    final color = change == null
        ? cs.onSurfaceVariant
        : (up ? AppColors.income(context) : AppColors.expense(context));
    final meta = <String>[
      if (ticker.volume != null) '${compact(ticker.volume!)} traded',
      if (ticker.dividendYield != null)
        'yield ${ticker.dividendYield!.toStringAsFixed(2)}%',
    ];

    return FadeSlideIn(
      index: 0,
      child: SoftCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ticker.symbol,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ticker.name ?? '',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      meta.join(' · '),
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  ksh2(ticker.price),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  change == null
                      ? '—'
                      : '${up ? '+' : ''}${change.toStringAsFixed(2)} '
                          '(${ticker.changePercent == null ? '—' : '${ticker.changePercent!.toStringAsFixed(2)}%'})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.color,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String message;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Text(
          'Quotes are cached on this device and are not real-time. '
          'The feed is read-only.',
          style: TextStyle(
            fontSize: 11,
            color: cs.onSurfaceVariant.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }
}

/// Wall-clock time in EAT (UTC+3) for an instant that may be UTC or local.
String _eatTime(DateTime when) {
  final eat = when.toUtc().add(const Duration(hours: 3));
  return '${eat.hour.toString().padLeft(2, '0')}:'
      '${eat.minute.toString().padLeft(2, '0')}';
}

/// Human-readable age of [when] relative to now.
String _relative(DateTime when) {
  final diff = DateTime.now().difference(when);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}
