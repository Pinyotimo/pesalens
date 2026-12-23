import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/bucket.dart';
import '../../data/database.dart';
import '../reports/report_service.dart';
import 'insight_models.dart';
import '../../core/network_policy.dart';

/// Thrown when the AI proxy cannot be reached or rejects the request.
/// The UI shows a local, non-sending fallback instead of failing silently.
class InsightAiException implements Exception {
  final String message;
  final int? statusCode;

  const InsightAiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Turns the app's existing `/categorize` proxy URL into the `/insights`
/// endpoint on the same host. The URL and `x-ai-key` secret flow are unchanged.
class InsightAiClient {
  final http.Client _http;
  final String endpoint;
  final String apiKey;
  final Duration timeout;

  InsightAiClient({
    required this.endpoint,
    this.apiKey = '',
    http.Client? client,
    this.timeout = const Duration(seconds: 45),
  }) : _http = client ?? http.Client();

  static String insightsEndpoint(String configuredUrl) {
    final uri = Uri.parse(configuredUrl.trim());
    final categorize = '/categorize';
    if (uri.path.endsWith(categorize)) {
      final base = uri.path.substring(0, uri.path.length - categorize.length);
      return uri.replace(path: '$base/insights').toString();
    }
    if (uri.path.isEmpty || uri.path == '/') {
      return uri.replace(path: '/insights').toString();
    }
    // A custom endpoint is treated as a base URL: keep its directory and add
    // /insights, so /v1/chat becomes /v1/insights.
    final sep = uri.path.lastIndexOf('/');
    final dir = sep <= 0 ? '/' : uri.path.substring(0, sep + 1);
    return uri.replace(path: '${dir}insights').toString();
  }

  Future<InsightAiResponse> send(Map<String, dynamic> payload) async {
    final problem = transportProblem(Uri.parse(endpoint));
    if (problem != null) throw InsightAiException(problem);
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (apiKey.isNotEmpty) headers['x-ai-key'] = apiKey;
    final http.Response res;
    try {
      res = await _http
          .post(
            Uri.parse(endpoint),
            headers: headers,
            body: jsonEncode(payload),
          )
          .timeout(timeout);
    } catch (e) {
      throw InsightAiException(
        'Could not reach the AI proxy ($e). Check that it is running and '
        'that the URL is correct; local insights still work.',
      );
    }
    if (res.statusCode != 200) {
      throw InsightAiException(_errorMessage(res), statusCode: res.statusCode);
    }
    final body = res.body.trim();
    if (body.isEmpty) {
      throw const InsightAiException(
          'The AI proxy returned an empty response.');
    }
    try {
      return InsightAiResponse.parse(body);
    } on FormatException {
      throw const InsightAiException(
        'The AI proxy returned an unreadable response.',
      );
    }
  }

  void close() => _http.close();

  String _errorMessage(http.Response res) {
    var detail = res.body.trim();
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['error'] is String) {
        detail = decoded['error'] as String;
      }
    } catch (_) {
      // Keep the raw body when the proxy did not return JSON.
    }
    final hint = switch (res.statusCode) {
      401 =>
        '\nCheck that AI_PROXY_SECRET on the proxy matches the secret saved in AI Insights.',
      404 ||
      501 =>
        '\nThis proxy does not expose /insights yet. Local insights still work.',
      429 => '\nThe AI proxy is rate limited; wait a minute and try again.',
      502 ||
      503 =>
        '\nThe AI provider or proxy is unavailable; local insights still work.',
      _ => '',
    };
    return 'AI proxy ${res.statusCode}: $detail$hint';
  }
}

/// The exact JSON body sent to the proxy. Built by [InsightAiPayload.build] so
/// tests and the "what is sent" preview always show the same bytes.
class InsightAiPayload {
  /// Most transactions ever listed in one request; totals always cover all.
  static const maxTransactions = 80;

  /// Request for a written summary of one period.
  static Map<String, dynamic> buildPeriod({
    required ReportPeriod period,
    required DateRange range,
    required ReportSummary current,
    required ReportSummary previous,
    required List<TxRow> rows,
  }) {
    Map<String, dynamic> totals(ReportSummary s) => {
          'income': s.income,
          'expenses': s.expenses,
          'fees': s.fees,
          'transactions': s.count,
        };
    List<Map<String, dynamic>> named(Iterable<MapEntry<String, double>> e) => [
          for (final x in e) {'name': x.key, 'amount': x.value},
        ];

    return {
      'app': 'Pesa Planner',
      'period': {
        'type': period.name,
        'label': labelFor(period, range),
        'from': _date(range.start),
        'to':
            _date(DateTime(range.end.year, range.end.month, range.end.day - 1)),
      },
      'locale': 'en-KE',
      'currency': 'KES',
      'totals': totals(current),
      'previousTotals': totals(previous),
      'categories': named(current.byCategory.entries),
      'topPayees': named(current.topPayees),
      'transactions': _transactions(rows),
      'insights': const <Map<String, dynamic>>[],
    };
  }

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  // Deliberately minimal: no transaction codes, balances, raw SMS text or
  // notes. The counterparty is already phone-stripped by the M-Pesa parser.
  static List<Map<String, dynamic>> _transactions(List<TxRow> rows) {
    final largest = [...rows]..sort((a, b) => b.amount.compareTo(a.amount));
    final kept = largest.take(maxTransactions).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return [
      for (final r in kept)
        {
          'date': _date(r.timestamp),
          'type': r.type,
          'amount': r.amount,
          'fee': r.fee,
          'counterparty': r.counterparty,
          'category': r.category,
          'bucket': r.bucket,
        },
    ];
  }

  static Map<String, dynamic> build({
    required DateTime now,
    required List<TxRow> rows,
    required List<Insight> insights,
  }) {
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month + 1, 1);
    final month = rows
        .where((r) =>
            r.timestamp
                .isAfter(start.subtract(const Duration(milliseconds: 1))) &&
            r.timestamp.isBefore(end))
        .toList();

    double total(bool Function(TxRow r) test) =>
        month.where(test).fold(0.0, (sum, r) => sum + r.amount);
    double totalFees() => month.fold(0.0, (sum, r) => sum + r.fee);

    return {
      'app': 'Pesa Planner',
      'month': '${now.year}-${now.month.toString().padLeft(2, '0')}',
      'locale': 'en-KE',
      'currency': 'KES',
      'totals': {
        'income': total((r) => r.bucket == Bucket.income),
        'expenses': total((r) => r.bucket == Bucket.expense),
        'fees': totalFees(),
        'transactions': month.length,
      },
      'transactions': _transactions(month),
      'insights': [
        for (final i in insights)
          {
            'id': i.id,
            'kind': i.kind.name,
            'title': i.title,
            'amount': i.amount,
            'category': i.category,
          },
      ],
    };
  }
}

class InsightAiResponse {
  final String? summary;
  final Map<String, String> wording;
  final String raw;

  const InsightAiResponse({
    this.summary,
    this.wording = const {},
    required this.raw,
  });

  static InsightAiResponse parse(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      throw const InsightAiException(
          'The AI proxy returned an empty response.');
    }

    Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      decoded = null;
    }

    if (decoded is String) {
      return InsightAiResponse(raw: decoded, summary: decoded);
    }
    if (decoded is! Map) {
      // Plain text from a simple proxy is treated as the monthly summary.
      return InsightAiResponse(raw: trimmed, summary: trimmed);
    }

    final summary = _firstString(decoded, const [
      'text',
      'summary',
      'message',
      'content',
    ]);

    final wording = <String, String>{};
    final rawWording = decoded['wording'];
    if (rawWording is Map) {
      for (final e in rawWording.entries) {
        final value = e.value;
        if (e.key is String && value is String && value.trim().isNotEmpty) {
          wording[e.key as String] = value;
        }
      }
    }

    if (summary == null && wording.isEmpty) {
      // Allow a bare {"<insightId>": "rewritten text"} response.
      for (final e in decoded.entries) {
        final value = e.value;
        if (e.key is String && value is String && value.trim().isNotEmpty) {
          wording[e.key as String] = value;
        }
      }
    }

    if (summary == null && wording.isEmpty) {
      throw const InsightAiException(
        'The AI proxy returned no usable wording.',
      );
    }
    return InsightAiResponse(summary: summary, wording: wording, raw: trimmed);
  }

  static String? _firstString(Map decoded, List<String> keys) {
    for (final key in keys) {
      final value = decoded[key];
      if (value is String && value.trim().isNotEmpty) return value;
    }
    return null;
  }
}
