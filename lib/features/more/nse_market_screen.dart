import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/market_status.dart';
import '../../core/models/nse_quote.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../charts/sparkline.dart';
import '../../core/network_policy.dart';

/// SharedPreferences key holding the JSON feed URL.
const kNseFeedUrlKey = 'nse_feed_url';

/// Optional proxy key, sent as `x-api-key` when set.
const kNseApiKeyKey = 'nse_api_key';

/// Local proxy (proxy/server.js listens on port 3000). Replace with a static
/// JSON URL (e.g. the repo's `data` branch or Pages) for a hosted feed.
/// The emulator's address for a proxy on the developer's PC. A release build
/// has no default: on anyone else's phone it could only fail.
const kDefaultNseFeedUrl = kReleaseMode ? '' : 'http://10.0.2.2:3000/api/nse';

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
  final problem = transportProblem(uri);
  if (problem != null) throw StateError(problem);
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

  /// Overrides the clock used for market hours and data freshness. Defaults to
  /// the system clock; tests pass a fixed instant so open/closed and stale
  /// states are deterministic.
  final DateTime Function()? clock;

  /// Feed used until the user saves one; empty means not set up.
  final String defaultUrl;

  const NseMarketScreen({
    super.key,
    required this.db,
    this.fetcher,
    this.pollInterval,
    this.clock,
    this.defaultUrl = kDefaultNseFeedUrl,
  });

  @override
  State<NseMarketScreen> createState() => _NseMarketScreenState();
}

class _NseMarketScreenState extends State<NseMarketScreen> {
  late NseQuoteFetcher _fetcher;

  List<NseTicker> _tickers = <NseTicker>[];
  Map<String, List<({DateTime day, double price})>> _prices = const {};
  DateTime? _lastGoodAt;
  bool _sample = false;
  bool _sandbox = false;
  String? _feedDisclaimer;
  Object? _error;
  bool _attempted = false;
  bool _fetching = false;

  late final TextEditingController _urlController;
  late final TextEditingController _keyController;
  late String _url = widget.defaultUrl;
  String _apiKey = '';
  Timer? _poll;
  final FocusNode _urlFocus = FocusNode();
  final GlobalKey _feedCardKey = GlobalKey();
  String? _urlError;

  DateTime _now() => widget.clock?.call() ?? DateTime.now();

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
    _urlFocus.dispose();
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
      _url = prefs.getString(kNseFeedUrlKey) ?? widget.defaultUrl;
      _apiKey = prefs.getString(kNseApiKeyKey) ?? '';
    } catch (_) {
      // Preferences unavailable (e.g. a bare test host): use the default feed
      // and ignore saves rather than crashing the screen.
      _url = widget.defaultUrl;
      _apiKey = '';
    }
    _urlController.text = _url;
    _keyController.text = _apiKey;
  }

  Future<void> _loadCache() async {
    final rows = await widget.db.tickers();
    final prices = await widget.db.priceHistory();
    if (!mounted) return;
    setState(() {
      _prices = prices;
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
    if (_url.isEmpty) {
      setState(() => _attempted = true);
      return;
    }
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
      final prices = await widget.db.priceHistory();
      if (!mounted) return;
      setState(() {
        _prices = prices;
        _tickers = rows;
        _lastGoodAt = payload.updatedAt ?? _now();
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
    // Clearing the field goes back to "not set up" where there is no default.
    final clearing = url.isEmpty && widget.defaultUrl.isEmpty;
    final uri = Uri.tryParse(clearing ? 'https://unset' : url);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      final s0 = AppStrings.of(context);
      setState(() => _urlError = s0.t('nse.invalidUrl'));
      return;
    }
    final problem = transportProblem(uri);
    if (problem != null) {
      setState(() => _urlError = problem);
      return;
    }
    _url = clearing ? '' : uri.toString();
    _apiKey = _keyController.text.trim();
    _urlController.text = _url;
    _urlError = null;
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
      final s0 = AppStrings.of(context);
      _showMessage(s0.t('nse.saved'));
    }
    if (refresh) await _refresh();
  }

  void _resetFeed() {
    _urlController.text = widget.defaultUrl;
    _keyController.text = '';
    _urlError = null;
    unawaited(_saveSettings());
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Focuses the feed URL and scrolls the feed card into view. Used by the
  /// "Check feed settings" action so an offline/empty screen has one obvious
  /// next step.
  void _focusFeed() {
    final context = _feedCardKey.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        alignment: 0.2,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
    _urlFocus.requestFocus();
  }

  void _armPoll() {
    _poll?.cancel();
    final interval = widget.pollInterval ??
        (isMarketOpen(_now()) ? kNsePollInterval : kNseIdlePollInterval);
    _poll = Timer(interval, () {
      _refresh().whenComplete(() {
        if (mounted) _armPoll();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = _now();
    final state = classifyFeed(
      cached: _tickers,
      lastGoodAt: _lastGoodAt,
      error: _error,
      hasAttempted: _attempted,
      isFetching: _fetching,
      now: now,
    );
    final s = AppStrings.of(context);

    final cs = Theme.of(context).colorScheme;
    final maxMove = _tickers
        .map((ticker) => (ticker.change ?? 0).abs())
        .fold<double>(0, (best, value) => value > best ? value : best);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('nse.title')),
        actions: [
          IconButton(
            onPressed: _fetching ? null : () => unawaited(_refresh()),
            icon: Icon(_fetching ? Icons.sync_rounded : Icons.refresh_rounded),
            tooltip: _fetching ? s.t('nse.refreshing') : s.t('nse.refresh'),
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
                icon: state == NseFeedState.offline
                    ? Icons.wifi_off_rounded
                    : Icons.schedule_rounded,
                color: state == NseFeedState.offline
                    ? cs.error
                    : AppColors.warning(context),
                message: state == NseFeedState.offline
                    ? _offlineMessage()
                    : _staleMessage(),
                actionLabel: _tickers.isEmpty && state == NseFeedState.offline
                    ? s.t('nse.checkFeed')
                    : s.t('nse.retry'),
                onAction: _tickers.isEmpty && state == NseFeedState.offline
                    ? _focusFeed
                    : () => unawaited(_refresh()),
              ),
            ],
            const SizedBox(height: 16),
            FadeSlideIn(index: 1, child: _feedCard(context)),
            const SizedBox(height: 16),
            SectionHeader(
              s.t('nse.quotes'),
              action: s.f('nse.tickerCount', {'count': '${_tickers.length}'}),
            ),
            if (_tickers.isEmpty)
              EmptyState(
                icon: state == NseFeedState.offline
                    ? Icons.wifi_off_rounded
                    : Icons.signal_cellular_off_rounded,
                title: state == NseFeedState.offline
                    ? s.t('nse.noQuotesOfflineTitle')
                    : s.t('nse.noQuotesTitle'),
                message: _url.isEmpty
                    ? s.t('nse.notSetUp')
                    : state == NseFeedState.offline
                        ? s.t('nse.noQuotesOfflineBody')
                        : s.t('nse.noQuotesBody'),
                actionLabel: _url.isEmpty ||
                        (_tickers.isEmpty && state == NseFeedState.offline)
                    ? s.t('nse.checkFeed')
                    : (state == NseFeedState.empty ? s.t('nse.refresh') : null),
                onAction: _url.isEmpty ||
                        (_tickers.isEmpty && state == NseFeedState.offline)
                    ? _focusFeed
                    : (state == NseFeedState.empty
                        ? () => unawaited(_refresh())
                        : null),
              )
            else
              for (final ticker in _tickers) ...[
                _QuoteRow(
                  ticker: ticker,
                  maxMove: maxMove,
                  history: [
                    for (final p in _prices[ticker.symbol] ?? const []) p.price
                  ],
                ),
                const SizedBox(height: 8),
              ],
            const SizedBox(height: 16),
            _Disclaimer(
              text:
                  _feedDisclaimer ?? AppStrings.of(context).t('nse.disclaimer'),
            ),
          ],
        ),
      ),
    );
  }

  String _offlineMessage() {
    final detail = _error?.toString() ?? 'the request failed';
    final s = AppStrings.of(context);
    return _tickers.isEmpty
        ? s.f('nse.offlineEmpty', {'detail': detail})
        : s.f('nse.offlineFresh', {'detail': detail});
  }

  String _staleMessage() {
    final s = AppStrings.of(context);
    final age =
        _lastGoodAt == null ? 'unknown' : _relative(_lastGoodAt!, s, _now());
    return s.f('nse.staleMessage', {'age': age});
  }

  Widget _statusCard(BuildContext context, NseFeedState state) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    final open = isMarketOpen(_now());
    final stateColor = switch (state) {
      NseFeedState.live => AppColors.income(context),
      NseFeedState.stale => AppColors.warning(context),
      NseFeedState.offline => cs.error,
      NseFeedState.empty || NseFeedState.loading => cs.onSurfaceVariant,
    };
    final stateLabel = switch (state) {
      NseFeedState.live => s.t('nse.live'),
      NseFeedState.stale => s.t('nse.stale'),
      NseFeedState.offline => s.t('nse.offline'),
      NseFeedState.empty => s.t('nse.emptyState'),
      NseFeedState.loading => s.t('nse.loading'),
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
                      open ? s.t('nse.marketOpen') : s.t('nse.marketClosed'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.t('nse.hours'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _Pill(label: stateLabel, color: stateColor),
              _Pill(
                label: open ? s.t('nse.open') : s.t('nse.closed'),
                color: open ? AppColors.income(context) : cs.onSurfaceVariant,
              ),
              _Pill(label: s.t('nse.delayed'), color: cs.primary),
              if (_sandbox) ...[
                _Pill(
                  label: s.t('nse.sandbox'),
                  color: AppColors.warning(context),
                ),
              ],
              if (_sample) ...[
                _Pill(
                  label: s.t('nse.sample'),
                  color: AppColors.warning(context),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _lastGoodAt == null
                ? (state == NseFeedState.loading
                    ? s.t('nse.waitingFirst')
                    : s.t('nse.noDataYet'))
                : s.f('nse.updated', {
                    'time': _eatTime(_lastGoodAt!),
                    'relative': _relative(_lastGoodAt!, s, _now()),
                  }),
            style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
          ),
          if (!open) ...[
            const SizedBox(height: 2),
            Text(
              s.f('nse.reopens', {'time': _nextOpenTime(_now())}),
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  /// The next weekday 09:00 EAT, formatted HH:MM, for the closed-state line.
  String _nextOpenTime(DateTime now) {
    final eat = now.toUtc().add(const Duration(hours: 3));
    var candidate = DateTime(eat.year, eat.month, eat.day, 9, 0);
    while (candidate.weekday >= DateTime.saturday ||
        (candidate.year == eat.year &&
            candidate.month == eat.month &&
            candidate.day == eat.day &&
            candidate.isBefore(eat))) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return '${candidate.hour.toString().padLeft(2, '0')}:00';
  }

  Widget _feedCard(BuildContext context) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return SoftCard(
      key: _feedCardKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(
                icon: Icons.cloud_outlined,
                color: cs.primary,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('nse.feed'),
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.t('nse.feedHint'),
                      style: textTheme.bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _urlController,
            focusNode: _urlFocus,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onChanged: (_) {
              if (_urlError != null) setState(() => _urlError = null);
            },
            decoration: InputDecoration(
              labelText: s.t('nse.urlLabel'),
              hintText: s.t('nse.urlHint'),
              border: const OutlineInputBorder(),
              errorText: _urlError,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _keyController,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: s.t('nse.keyLabel'),
              hintText: s.t('nse.keyHint'),
              helperText: s.t('nse.keyStored'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _fetching ? null : () => unawaited(_saveSettings()),
            icon: const Icon(Icons.save_outlined, size: 18),
            label: Text(s.t('nse.saveRefresh')),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _fetching ? null : _resetFeed,
              icon: const Icon(Icons.restore, size: 18),
              label: Text(s.t('nse.useDefault')),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            s.t('nse.refreshHint'),
            style: textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _QuoteRow extends StatelessWidget {
  const _QuoteRow({
    required this.ticker,
    required this.maxMove,
    this.history = const [],
  });

  /// Recorded daily prices, oldest first.
  final List<double> history;

  final NseTicker ticker;

  /// Largest absolute move on the board, used to scale the range bar.
  final double maxMove;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    final change = ticker.change;
    final changePercent = ticker.changePercent;
    final price = ticker.price;
    final up = change != null && change > 0;
    final down = change != null && change < 0;
    final flat = change == null || change == 0;
    final color = change == null
        ? cs.onSurfaceVariant
        : up
            ? AppColors.income(context)
            : down
                ? AppColors.expense(context)
                : cs.onSurfaceVariant;
    final direction = change == null
        ? s.t('nse.unavailable')
        : up
            ? s.t('nse.up')
            : down
                ? s.t('nse.down')
                : s.t('nse.unchanged');
    final changeText = change == null
        ? '—'
        : '${up ? '+' : ''}${change.toStringAsFixed(2)} '
            '(${changePercent == null ? '—' : percentChange(changePercent, decimals: 2)})';
    final priceText = ksh2(price);
    final meta = <String>[
      if (ticker.volume != null)
        s.f('nse.traded', {'count': compact(ticker.volume!)}),
      if (ticker.dividendYield != null)
        s.f('nse.yield', {'value': ticker.dividendYield!.toStringAsFixed(2)}),
    ];
    final name = ticker.name?.isNotEmpty == true ? ticker.name! : ticker.symbol;

    final parts = <String>['$name ${ticker.symbol}', 'Price $priceText'];
    if (change == null) {
      parts.add(s.t('nse.unavailable'));
    } else {
      parts.add('$direction ${withoutArrows(changeText)}');
    }
    if (meta.isNotEmpty) parts.addAll(meta);
    final semantics = parts.join('. ');

    return FadeSlideIn(
      index: 0,
      child: SoftCard(
        child: Semantics(
          label: semantics,
          child: ExcludeSemantics(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stacked = constraints.maxWidth < 340;
                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ticker.symbol,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  name,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          // At large text sizes the price must shrink rather
                          // than push the row past the card edge.
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                priceText,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              changeText,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: color,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          meta.join(' · '),
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.85),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 6),
                      _QuoteTrendRow(
                        history: history,
                        change: change,
                        price: price,
                        maxMove: maxMove,
                        color: color,
                        flat: flat,
                      ),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ticker.symbol,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                name,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              priceText,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    changeText,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: color,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        meta.join(' · '),
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.85),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 6),
                    _QuoteTrendRow(
                      history: history,
                      change: change,
                      price: price,
                      maxMove: maxMove,
                      color: color,
                      flat: flat,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Trend sparkline plus a relative range bar for a quote's day move.
///
/// The sparkline uses the two points the feed actually provides (previous
/// close and last price) and the range bar scales the move against the
/// largest move on screen. Neither relies on colour: the row also shows an
/// arrow and signed text.
class _QuoteTrendRow extends StatelessWidget {
  const _QuoteTrendRow({
    required this.change,
    required this.price,
    required this.maxMove,
    required this.color,
    required this.flat,
    this.history = const [],
  });

  final List<double> history;
  final double? change;
  final double price;
  final double maxMove;
  final Color color;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final move = change;
    return SizedBox(
      height: 22,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (history.length > 1)
            Sparkline(values: history, color: color)
          else if (move != null && !flat)
            SizedBox(
              width: 56,
              height: 22,
              child: CustomPaint(
                painter:
                    _TrendPainter(change: move, price: price, color: color),
              ),
            )
          else
            const SizedBox(width: 56),
          const SizedBox(width: 10),
          Expanded(
            child: _MoveBar(
              change: change,
              maxMove: maxMove,
              color: color,
              track: cs.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}

class _MoveBar extends StatelessWidget {
  const _MoveBar({
    required this.change,
    required this.maxMove,
    required this.color,
    required this.track,
  });

  final double? change;
  final double maxMove;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    final value = change ?? 0;
    final magnitude =
        maxMove <= 0 ? 0.0 : (value.abs() / maxMove).clamp(0.0, 1.0).toDouble();
    return SizedBox(
      height: 12,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final center = width / 2;
          final length =
              (width * 0.5 * magnitude).clamp(0.0, width / 2).toDouble();
          final positive = value >= 0;
          final left = positive ? center : center - length;
          final right = positive ? center + length : center;
          return Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 5,
                height: 2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: track,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Positioned(
                left: left,
                width: (right - left).clamp(0.0, double.infinity).toDouble(),
                top: 4,
                height: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 1,
                  height: 12,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant
                      .withValues(alpha: 0.4),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter({
    required this.change,
    required this.price,
    required this.color,
  });

  final double change;
  final double price;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final last = Offset(size.width - 3, size.height - 4);
    final scale = (size.height - 12).clamp(0.0, double.infinity).toDouble();
    final relative = (change / (price == 0 ? 1 : price)).clamp(-0.35, 0.35);
    final previous = Offset(3, last.dy - relative.toDouble() * scale);
    final fill = Path()
      ..moveTo(previous.dx, previous.dy)
      ..lineTo(last.dx, last.dy)
      ..lineTo(last.dx, size.height)
      ..lineTo(previous.dx, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.14));
    canvas.drawLine(
      previous,
      last,
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(last, 2.4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.change != change || old.price != price || old.color != color;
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
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color color;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(message, style: const TextStyle(fontSize: 13))),
            ],
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: onAction,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(actionLabel!),
              ),
            ),
          ],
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
          AppStrings.of(context).t('nse.cachedNote'),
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
String _relative(DateTime when, AppStrings s, DateTime now) {
  final diff = now.difference(when);
  if (diff.inSeconds < 60) return s.t('nse.justNow');
  if (diff.inMinutes < 60) return s.f('nse.minAgo', {'n': '${diff.inMinutes}'});
  if (diff.inHours < 24) return s.f('nse.hourAgo', {'n': '${diff.inHours}'});
  return s.f('nse.dayAgo', {'n': '${diff.inDays}'});
}
