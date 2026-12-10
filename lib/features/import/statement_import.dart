import 'dart:typed_data';

import '../../core/models/mpesa_transaction.dart';
import '../../data/database.dart';
import '../categorize/categorizer.dart';

/// Thrown when the text is not an M-Pesa statement CSV (missing columns, empty
/// file, ...). The UI shows [message] instead of failing silently.
class StatementFormatException implements Exception {
  const StatementFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Title shown when a PDF statement is picked and can't be imported.
const String pdfStatementUnsupportedTitle =
    "PDF statements aren't supported yet";

/// Why a PDF is refused, and what the user can do instead.
///
/// PDF text extraction is not dependable on-device: embedded fonts, scanned
/// pages and encrypted files can all lose or garble text, so importing a PDF
/// could silently miss or mis-read transactions. The app therefore asks for a
/// CSV instead of guessing.
const String pdfStatementUnsupportedMessage =
    "Pesa Planner can import M-Pesa and bank statements as CSV, but it cannot "
    'reliably read PDF text on-device. Embedded fonts, scanned pages and '
    'encrypted files can lose or garble text, so importing a PDF could miss '
    'or mis-read transactions.\n\n'
    'To import this statement, export it as CSV first:\n'
    '1. Open the statement in your M-Pesa or bank app.\n'
    '2. Choose Export/Download and select CSV (or Save as CSV) if it is '
    'offered. If your app only offers PDF, open the statement export on your '
    'bank/website or ask for a CSV statement.\n'
    '3. Back to the import screen and choose the CSV file instead.\n\n'
    'Nothing has been imported.';

/// True when [bytes] are a PDF (a %PDF- header preceded only by a BOM or
/// whitespace within the first 1 KB) or [fileName] ends in .pdf. An explicit
/// .csv name wins so a "%PDF" note inside a cell can't be mistaken for a PDF.
///
/// This is checked before the statement parser so a PDF is never fed to CSV
/// parsing as text and never partially imported.
bool looksLikePdfFile({String? fileName, Uint8List? bytes}) {
  if (fileName != null) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) return true;
    // Trust an explicit CSV name so a "%PDF" note in a cell can't hijack it.
    if (lower.endsWith('.csv')) return false;
  }
  if (bytes == null || bytes.length < 5) return false;
  final head = bytes.length < 1024 ? bytes : bytes.sublist(0, 1024);
  final text = String.fromCharCodes(head);
  final header = text.indexOf('%PDF-');
  if (header == -1) return false;

  // Allow a BOM/whitespace preamble, but not arbitrary CSV text before the
  // header. A file with a different extension and a real PDF header is still
  // detected; a PDF under another name without a clean preamble falls back to
  // the parser's "not a CSV" error rather than being misread.
  for (var i = 0; i < header; i++) {
    final code = text.codeUnitAt(i);
    final isPreamble = code == 0xFEFF ||
        code == 0x20 || // space
        code == 0x09 || // tab
        code == 0x0A || // LF
        code == 0x0D; // CR
    if (!isPreamble) return false;
  }
  return true;
}

/// One data row of a statement: either a parsed transaction or the raw line
/// plus the reason it could not be parsed (which gets stored in the unparsed
/// table so nothing is silently lost).
class StatementCsvRow {
  const StatementCsvRow.parsed(MpesaTransaction tx, String raw, [int line = 0])
      : this(tx: tx, raw: raw, line: line);

  const StatementCsvRow.invalid(String raw, String error, [int line = 0])
      : this(tx: null, raw: raw, error: error, line: line);

  const StatementCsvRow({
    required this.tx,
    required this.raw,
    this.error,
    this.line = 0,
  });

  final MpesaTransaction? tx;
  final String raw;
  final String? error;

  /// 1-based line number in the file (the header is line 1), or 0 when the
  /// caller built the row itself. Used to point the user at the offending line.
  final int line;
}

class StatementCsvParseResult {
  const StatementCsvParseResult(this.rows, this.skippedNotCompleted);

  /// Parsed transactions and unparseable rows. Rows whose status is not
  /// completed are excluded: they are not transactions and are not stored.
  final List<StatementCsvRow> rows;

  /// Data rows skipped because their status was not completed.
  final int skippedNotCompleted;
}

/// Reads an M-Pesa statement export (CSV) into transactions.
///
/// The receipt number is the dedupe key, the same key `SmsImporter` uses, so a
/// row that already exists in the database (or was deleted by the user) is
/// counted as a duplicate instead of being added twice.
class StatementCsvParser {
  const StatementCsvParser();

  static final _amountToken = RegExp(r'[-+]?\(?\s*\d[\d,]*(?:\.\d+)?\s*\)?');

  /// A payee is only extracted when the details actually name one, so generic
  /// lines such as "Cash deposit" stay null instead of becoming a payee.
  static final _payeePattern = RegExp(
    r'^\s*(?:paid\s+to|withdrawn\s+from|sent\s+to|received\s+from|'
    r'credited\s+with|paid\s+into)\s+([\s\S]+?)\s*$',
    caseSensitive: false,
  );

  static final _dmyTime = RegExp(
    r'^(\d{1,2})[/.](\d{1,2})[/.](\d{2,4})[ T]+(\d{1,2}):(\d{2})'
    r'(?::(\d{2}))?\s*([AP]M)?(?:\s*(?:EAT|UTC))?$',
    caseSensitive: false,
  );

  static final _ymdTime = RegExp(
    r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})[ T]+(\d{1,2}):(\d{2})'
    r'(?::(\d{2}))?(?:\s*(?:EAT|UTC))?$',
  );

  static final _dmyDate = RegExp(
    r'^(\d{1,2})[/.](\d{1,2})[/.](\d{2,4})(?:\s*(?:EAT|UTC))?$',
  );

  static final _dmyMonth = RegExp(
    r'^(\d{1,2})\s+([A-Za-z]{3,9})\s+(\d{4})'
    r'(?:[ T]+(\d{1,2}):(\d{2}))?(?:\s*(?:EAT|UTC))?$',
  );

  static const _months = <String, int>{
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  /// Header names are normalised (lowercase, no punctuation) and mapped to
  /// internal keys. Both the M-Pesa app export and common variants are covered.
  static final _columns = <String, String>{
    'receiptno': 'receipt',
    'receipt': 'receipt',
    'receiptnumber': 'receipt',
    'mpesareceiptno': 'receipt',
    'reference': 'receipt',
    'transactionid': 'receipt',
    'transactionref': 'receipt',
    'tranid': 'receipt',
    'completiontime': 'time',
    'transactiontime': 'time',
    'datetime': 'time',
    'transactiondate': 'time',
    'date': 'time',
    'time': 'time',
    'timestamp': 'time',
    'details': 'details',
    'detail': 'details',
    'description': 'details',
    'particulars': 'details',
    'narration': 'details',
    'remarks': 'details',
    'status': 'status',
    'transactionstatus': 'status',
    'stat': 'status',
    'result': 'status',
    'paidin': 'paidIn',
    'paidinksh': 'paidIn',
    'amountin': 'paidIn',
    'moneyin': 'paidIn',
    'credit': 'paidIn',
    'received': 'paidIn',
    'withdrawn': 'withdrawn',
    'withdrawnksh': 'withdrawn',
    'amountout': 'withdrawn',
    'moneyout': 'withdrawn',
    'debit': 'withdrawn',
    'debited': 'withdrawn',
    'sent': 'withdrawn',
    'amount': 'amount',
    'transactionamount': 'amount',
    'transactionvalue': 'amount',
    'balance': 'balance',
    'balanceksh': 'balance',
    'availbalance': 'balance',
    'runningbalance': 'balance',
    'currentbalance': 'balance',
  };

  /// Parses CSV text. Throws [StatementFormatException] when the file has no
  /// usable header (in particular when it is a PDF or another format).
  static StatementCsvParseResult parse(String csv) {
    final text = _normalise(csv);
    if (text.trim().isEmpty) {
      throw const StatementFormatException('The file is empty.');
    }

    final lines = _split(text, _sniffDelimiter(text));
    final headerIndex =
        lines.indexWhere((l) => l.fields.any((f) => f.trim().isNotEmpty));
    if (headerIndex < 0) {
      throw const StatementFormatException('The file is empty.');
    }

    final header = lines[headerIndex].fields.map(_headerKey).toList();
    final indexes = <String, int>{};
    for (var i = 0; i < header.length; i++) {
      final key = _columns[header[i]];
      if (key != null && !indexes.containsKey(key)) indexes[key] = i;
    }

    final hasAmount = indexes.containsKey('amount');
    final headerHasReceipt = indexes.containsKey('receipt');
    if (!headerHasReceipt &&
        (hasAmount ||
            indexes.containsKey('paidIn') ||
            indexes.containsKey('withdrawn'))) {
      return _parseBankRows(lines, headerIndex, indexes, header.length);
    }
    if (!indexes.containsKey('receipt')) {
      throw const StatementFormatException(
        'No "Receipt No." column found. Export the statement as CSV from the '
        'M-Pesa app (it needs receipt number, completion time, details, '
        'status, paid in and withdrawn columns). PDF statements are not '
        'supported yet, so export or save this one as CSV first.',
      );
    }
    if (!indexes.containsKey('paidIn') &&
        !indexes.containsKey('withdrawn') &&
        !hasAmount) {
      throw const StatementFormatException(
        'No "Paid In", "Withdrawn" or "Amount" column found. This does not '
        'look like a bank or M-Pesa statement CSV.',
      );
    }

    final rows = <StatementCsvRow>[];
    var skipped = 0;

    for (var i = headerIndex + 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.fields.every((f) => f.trim().isEmpty)) continue;

      // More fields than the header means an unquoted thousands separator
      // (or similar) shifted the columns: keep the line instead of importing
      // a transaction with the wrong amount.
      if (line.fields.length > header.length) {
        rows.add(StatementCsvRow.invalid(
          line.raw,
          'Wrong number of columns '
          '(${line.fields.length}, expected ${header.length})',
          i + 1,
        ));
        continue;
      }

      String? cell(String key) {
        final index = indexes[key];
        if (index == null || index >= line.fields.length) return null;
        return line.fields[index].trim();
      }

      final status = cell('status') ?? '';
      if (status.isNotEmpty && !_isCompleted(status)) {
        skipped++;
        continue;
      }

      final raw = line.raw;
      final receipt = (cell('receipt') ?? '').toUpperCase();
      final details = cell('details') ?? '';
      if (headerHasReceipt && receipt.isEmpty) {
        rows.add(StatementCsvRow.invalid(raw, 'Missing receipt number', i + 1));
        continue;
      }
      final paid = parseAmount(cell('paidIn'));
      final withdrawn = parseAmount(cell('withdrawn'));
      final amount = hasAmount ? parseAmount(cell('amount')) : null;
      final timestamp = _parseDateTime(cell('time'));

      if (timestamp == null) {
        rows.add(StatementCsvRow.invalid(
            raw, 'Missing or unreadable completion time', i + 1));
        continue;
      }

      double signed;
      TxType type;
      if (indexes.containsKey('paidIn') || indexes.containsKey('withdrawn')) {
        final fromPaidIn = (paid ?? 0) != 0;
        signed = fromPaidIn ? paid! : (withdrawn ?? 0);
        if (signed == 0) {
          rows.add(StatementCsvRow.invalid(
              raw, 'No paid-in or withdrawn amount', i + 1));
          continue;
        }
        final agentWithdrawal =
            RegExp(r'^\s*withdrawn\s+from\b', caseSensitive: false)
                .hasMatch(details);
        type = fromPaidIn
            ? TxType.received
            : (agentWithdrawal ? TxType.withdraw : TxType.sent);
      } else if (amount != null) {
        final bankSigned = _bankSigned(cell('amount'), cell('type'), details);
        if (bankSigned == 0) {
          rows.add(StatementCsvRow.invalid(
              raw, 'No amount or unrecognized direction', i + 1));
          continue;
        }
        signed = bankSigned;
        type = _bankType(signed, details);
      } else {
        rows.add(StatementCsvRow.invalid(
            raw, 'No paid-in, withdrawn or amount column', i + 1));
        continue;
      }

      final code = !headerHasReceipt && receipt.isEmpty
          ? _bankCode(timestamp, details, signed.abs())
          : receipt;
      rows.add(StatementCsvRow.parsed(
        MpesaTransaction(
          code: code,
          // The column decides the direction. An explicit "withdrawn from"
          // line is a cash withdrawal; any other payout is a payment to a
          // recipient, which keeps the categoriser on the payee (Naivas ->
          // Groceries, KPLC -> Utilities) instead of lumping everything into
          // Cash Withdrawal.
          type: type,
          amount: signed.abs(),
          balance: parseAmount(cell('balance')),
          counterparty: _payee(details),
          timestamp: timestamp,
          raw: raw,
        ),
        raw,
        i + 1,
      ));
    }

    return StatementCsvParseResult(rows, skipped);
  }

  /// Parses a bank statement that has no receipt number: a signed Amount
  /// (or Debit/Credit) plus a date and description. Rows get a stable
  /// synthetic code so re-importing the same file is a duplicate, not a
  /// second set of transactions.
  static StatementCsvParseResult _parseBankRows(
    List<_CsvRow> lines,
    int headerIndex,
    Map<String, int> indexes,
    int headerLength,
  ) {
    final rows = <StatementCsvRow>[];
    var skipped = 0;

    for (var i = headerIndex + 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.fields.every((f) => f.trim().isEmpty)) continue;

      if (line.fields.length > headerLength) {
        rows.add(StatementCsvRow.invalid(
          line.raw,
          'Wrong number of columns '
          '(${line.fields.length}, expected $headerLength)',
          i + 1,
        ));
        continue;
      }

      String? cell(String key) {
        final index = indexes[key];
        if (index == null || index >= line.fields.length) return null;
        return line.fields[index].trim();
      }

      final status = cell('status') ?? '';
      if (status.isNotEmpty && !_isCompleted(status)) {
        skipped++;
        continue;
      }

      final raw = line.raw;
      final details = cell('details') ?? '';
      final timestamp = _parseDateTime(cell('time'));
      if (timestamp == null) {
        rows.add(StatementCsvRow.invalid(
            raw, 'Missing or unreadable date/time', i + 1));
        continue;
      }

      final paid = parseAmount(cell('paidIn'));
      final withdrawn = parseAmount(cell('withdrawn'));
      final amount = parseAmount(cell('amount'));
      double signed;
      if (paid != null || withdrawn != null) {
        signed = (paid ?? 0) != 0 ? paid! : -(withdrawn ?? 0);
      } else if (amount != null) {
        signed = _bankSigned(cell('amount'), cell('type'), details);
      } else {
        rows.add(StatementCsvRow.invalid(
            raw, 'No amount or unrecognized direction', i + 1));
        continue;
      }
      if (signed == 0) {
        rows.add(StatementCsvRow.invalid(
            raw, 'No amount or unrecognized direction', i + 1));
        continue;
      }

      final receipt = (cell('receipt') ?? '').trim();
      rows.add(StatementCsvRow.parsed(
        MpesaTransaction(
          code: receipt.isEmpty
              ? _bankCode(timestamp, details, signed.abs())
              : receipt.toUpperCase(),
          type: _bankType(signed, details),
          amount: signed.abs(),
          balance: parseAmount(cell('balance')),
          counterparty: _payee(details),
          timestamp: timestamp,
          raw: raw,
        ),
        raw,
        i + 1,
      ));
    }

    return StatementCsvParseResult(rows, skipped);
  }

  /// Direction for a single bank Amount column. A Type/Dr-Cr column wins;
  /// otherwise the sign wins, then the wording; a positive unsigned value is
  /// treated as money in.
  static double _bankSigned(String? raw, String? type, String details) {
    final parsed = parseAmount(raw);
    if (parsed == null || parsed == 0) return 0;

    final t = (type ?? '').toLowerCase();
    if (t.contains('credit') ||
        t.contains('paid in') ||
        t.contains('received') ||
        t.contains('deposit')) {
      return parsed.abs();
    }
    if (t.contains('debit') ||
        t.contains('withdrawal') ||
        t.contains('paid out') ||
        t.contains('sent')) {
      return -parsed.abs();
    }

    final text = raw!.trim();
    if (text.startsWith('(') || text.startsWith('-')) return -parsed.abs();
    if (text.startsWith('+')) return parsed.abs();

    final d = details.toLowerCase();
    if (RegExp(r'\b(withdraw|withdrawn|cash out|paid out|sent|debit|payment)\b')
        .hasMatch(d)) {
      return -parsed.abs();
    }
    return parsed.abs();
  }

  static TxType _bankType(double signed, String details) {
    if (signed >= 0) return TxType.received;
    final d = details.toLowerCase();
    if (RegExp(r'\b(withdraw|withdrawn|cash out|agent)\b').hasMatch(d)) {
      return TxType.withdraw;
    }
    return TxType.sent;
  }

  /// Deterministic, file-stable synthetic receipt for bank rows.
  static String _bankCode(
    DateTime timestamp,
    String details,
    double amount,
  ) {
    final seed = '${timestamp.millisecondsSinceEpoch}|'
        '${details.toUpperCase()}|${amount.toStringAsFixed(2)}';
    var hash = 0x811c9dc5;
    for (final unit in seed.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return 'BANK-${hash.toRadixString(16).padLeft(8, '0')}';
  }

  /// Parses a KSh amount, e.g. "1,200.00", "KSh 1,200", "(1,200.00)" or "-500".
  /// Returns null when the text contains no number.
  static double? parseAmount(String? raw) {
    if (raw == null) return null;
    final match = _amountToken.firstMatch(raw);
    if (match == null) return null;

    var token = match.group(0)!.trim();
    if (token.isEmpty) return null;

    final negative = token.startsWith('(') && token.endsWith(')');
    token = token.replaceAll('(', '').replaceAll(')', '');
    final negativeSign = token.startsWith('-');
    token = token.replaceAll(RegExp(r'[-+]'), '');

    final value = double.tryParse(token.replaceAll(',', ''));
    if (value == null) return null;
    return (negative || negativeSign) ? -value : value;
  }

  static bool _isCompleted(String status) =>
      _completedStatus.hasMatch(status.trim());

  static final _completedStatus = RegExp(
    r'^(?:completed|complete|success|successful|ok|paid)$',
    caseSensitive: false,
  );

  static String _headerKey(String raw) =>
      raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String _normalise(String csv) => csv
      .replaceAll('\uFEFF', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');

  /// M-Pesa exports use dd/mm/yyyy; comma/semicolon/tab exports are detected
  /// from the header so European-style files still open.
  static String _sniffDelimiter(String text) {
    final firstLine = text.split('\n').first;
    var best = ',';
    var bestCount = -1;
    for (final delimiter in [',', ';', '\t']) {
      final count = firstLine.split(delimiter).length - 1;
      if (count > bestCount) {
        bestCount = count;
        best = delimiter;
      }
    }
    return best;
  }

  static List<_CsvRow> _split(String text, String delimiter) {
    final rows = <_CsvRow>[];
    final fields = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    var start = 0;

    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (inQuotes) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(c);
        }
        continue;
      }

      if (c == '"') {
        inQuotes = true;
      } else if (c == delimiter) {
        fields.add(field.toString());
        field.clear();
      } else if (c == '\n') {
        fields.add(field.toString());
        field.clear();
        rows.add(_CsvRow(List.unmodifiable(fields), text.substring(start, i)));
        fields.clear();
        start = i + 1;
      } else {
        field.write(c);
      }
    }

    if (field.isNotEmpty || fields.isNotEmpty) {
      fields.add(field.toString());
      rows.add(_CsvRow(List.unmodifiable(fields), text.substring(start)));
    }
    return rows;
  }

  static DateTime? _parseDateTime(String? raw) {
    if (raw == null) return null;
    final s = raw.trim();
    if (s.isEmpty) return null;

    final dmy = _dmyTime.firstMatch(s);
    if (dmy != null) {
      // 24-hour times have no AM/PM marker: don't run them through % 12.
      var hour = int.parse(dmy[4]!);
      if (dmy[7] != null) {
        hour %= 12;
        if (dmy[7]!.toUpperCase() == 'PM') hour += 12;
      }
      final second = dmy[6] == null ? 0 : int.parse(dmy[6]!);
      return _dateTime(
        int.parse(dmy[1]!),
        int.parse(dmy[2]!),
        _year(dmy[3]!),
        hour,
        int.parse(dmy[5]!),
        second,
      );
    }

    final iso = _ymdTime.firstMatch(s);
    if (iso != null) {
      return _dateTime(
        int.parse(iso[3]!),
        int.parse(iso[2]!),
        int.parse(iso[1]!),
        int.parse(iso[4]!),
        int.parse(iso[5]!),
        iso[6] == null ? 0 : int.parse(iso[6]!),
      );
    }

    final dateOnly = _dmyDate.firstMatch(s);
    if (dateOnly != null) {
      return _dateTime(
        int.parse(dateOnly[1]!),
        int.parse(dateOnly[2]!),
        _year(dateOnly[3]!),
      );
    }

    final named = _dmyMonth.firstMatch(s);
    if (named != null) {
      final month = _months[named[2]!.substring(0, 3).toLowerCase()];
      if (month == null) return null;
      return _dateTime(
        int.parse(named[1]!),
        month,
        int.parse(named[3]!),
        named[4] == null ? 0 : int.parse(named[4]!),
        named[5] == null ? 0 : int.parse(named[5]!),
      );
    }

    return null;
  }

  static int _year(String value) {
    final y = int.parse(value);
    return y < 100 ? y + 2000 : y;
  }

  static DateTime? _dateTime(int day, int month, int year,
      [int hour = 0, int minute = 0, int second = 0]) {
    try {
      final dt = DateTime(year, month, day, hour, minute, second);
      // DateTime normalises out-of-range parts (31 Feb -> 3 Mar, month 20),
      // so reject anything that did not round-trip instead of importing a
      // silently shifted date.
      if (dt.year != year || dt.month != month || dt.day != day) return null;
      return dt;
    } on ArgumentError {
      return null;
    }
  }

  /// Pulls the payee out of the details, e.g.
  /// "Paid to NAIVAS SUPERMARKET, KOMAROCK" -> "NAIVAS SUPERMARKET, KOMAROCK".
  static String? _payee(String details) {
    final match = _payeePattern.firstMatch(details);
    if (match == null) return null;

    var who = match.group(1)!.trim();

    // "Paid to KENYA POWER for account 12345678" -> payee is KENYA POWER.
    who = who.replaceAll(
        RegExp(r'\s+for\s+account\s+\S+\s*$', caseSensitive: false), '');

    // "Withdrawn from 123456 - MARY AGENT" -> the agent is the payee.
    final dash = who.lastIndexOf(' - ');
    if (dash != -1) who = who.substring(dash + 3);

    // Drop a trailing phone number left in the details.
    who = who.replaceAll(RegExp(r'\s*\(?\+?\d{7,15}\)?\s*$'), '');

    who = who
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'[\s.,;:]+$'), '')
        .trim();
    return who.isEmpty ? null : who;
  }
}

class _CsvRow {
  const _CsvRow(this.fields, this.raw);

  final List<String> fields;
  final String raw;
}

/// Parses and imports a statement CSV into [db].
class StatementImporter {
  final AppDb db;

  StatementImporter(this.db);

  /// Imports [csv], returning counts for the UI. Throws
  /// [StatementFormatException] when the file is not a statement CSV.
  ///
  /// Every row is inserted inside one transaction, and a row whose receipt
  /// number already exists (or was deleted) is counted as a duplicate.
  Future<StatementImportResult> importCsv(
    String csv, {
    void Function(int done, int total)? onProgress,
  }) async {
    final parsed = StatementCsvParser.parse(csv);
    final categorizer = Categorizer(await db.learnedRules());
    final rows = parsed.rows;

    var added = 0;
    var duplicates = 0;
    var unparsed = 0;

    await db.transaction(() async {
      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        final tx = row.tx;
        if (tx == null) {
          // Keep the raw line so the user can see what was not understood.
          await db.addUnparsed(row.raw, null);
          unparsed++;
        } else {
          final ok = await db.addTransaction(
            tx,
            categorizer.categorize(tx),
            tx.timestamp ?? DateTime.now(),
            source: 'csv',
          );
          ok ? added++ : duplicates++;
        }

        final done = i + 1;
        if (done % 25 == 0 || done == rows.length) {
          onProgress?.call(done, rows.length);
          await Future<void>.delayed(Duration.zero); // let the UI paint
        }
      }
    });

    return StatementImportResult(
      rows.length + parsed.skippedNotCompleted,
      added,
      duplicates,
      unparsed,
      parsed.skippedNotCompleted,
    );
  }
}

class StatementImportResult {
  final int scanned, added, duplicates, unparsed, skippedNotCompleted;

  const StatementImportResult(
      this.scanned, this.added, this.duplicates, this.unparsed,
      [this.skippedNotCompleted = 0]);

  String get summary {
    if (scanned == 0) return 'No statement rows found.';
    final parts = <String>['$added new', '$duplicates duplicates'];
    if (skippedNotCompleted > 0) {
      parts.add('$skippedNotCompleted not completed');
    }
    if (unparsed > 0) parts.add('$unparsed not recognised');
    return 'Statement: $scanned rows — ${parts.join(', ')}.';
  }

  @override
  String toString() => summary;
}
