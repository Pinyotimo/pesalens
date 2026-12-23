import '../models/mpesa_transaction.dart';

/// Parses SMS from the major Kenyan banks.
///
/// Sender ids are matched loosely because carriers append prefixes, and the
/// bodies are parsed with a small set of shapes that the lenders share:
/// an amount, a debit/credit word, an optional dd/mm/yyyy timestamp and an
/// optional reference used as the dedupe key.
class BankParser {
  static final _amount =
      RegExp(r'(?:KES?|Ksh\.?)\s*([\d,]+(?:\.\d{2})?)', caseSensitive: false);

  static final _date = RegExp(
    r'(\d{1,2})/(\d{1,2})/(\d{2,4})'
    r'(?:\s+(?:at\s+)?(\d{1,2}):(\d{2})(?:\s*([AP]M))?)?',
    caseSensitive: false,
  );

  static final _reference = RegExp(
    r'(?:ref(?:erence)?\.?\s*[:#-]?\s*'
    r'|transaction(?:\s+id)?\.?\s*[:#-]\s*'
    r'|txn\.?\s*[:#-]\s*)'
    r'([A-Z0-9][A-Z0-9\-]{4,})',
    caseSensitive: false,
  );

  static final _account = RegExp(
    r'account\s*(?:no\.?|number)?\s*(?:x+)?(\d{4,})',
    caseSensitive: false,
  );

  static final _balance = RegExp(
    r'balance\s*(?:is|:)?\s*(?:KES?|Ksh\.?)\s*([\d,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );

  static final _transferToMpesa =
      RegExp(r'transfer\s+to\s+M[\-\s]?Pesa', caseSensitive: false);
  static final _transferFromMpesa =
      RegExp(r'transfer\s+from\s+M[\-\s]?Pesa', caseSensitive: false);

  static final _debit = RegExp(
    r'\bdebited?\b|\bwithdrawn\b|\bwithdrawal\b|\bpurchase\b|\bpaid out\b'
    r'|\bspent\b|\bATM\b',
    caseSensitive: false,
  );

  static final _credit = RegExp(
    r'\bcredited\b|\bcredit\b|\bdeposited\b|\bdeposit\b|\breceived\b|\btop[-\s]?up\b',
    caseSensitive: false,
  );

  /// Known sender names, upper-cased with punctuation and spaces removed.
  /// Matched exactly: a "contains" test would also trust names that merely
  /// include a bank's initials.
  static const _senders = {
    'EQUITYBANK': 'equity',
    'KCB': 'kcb',
    'KCBBANK': 'kcb',
    'KCBMPESA': 'kcb',
    'COOPBANK': 'coop',
    'NCBA': 'ncba',
    'NCBABANK': 'ncba',
    'NCBALOOP': 'ncba',
    'STANBIC': 'stanbic',
    'STANBICBANK': 'stanbic',
    'ABSA': 'absa',
    'ABSABANK': 'absa',
    'FAMILYBANK': 'family',
    'STANCHART': 'stanchart',
    'STANDARDCHARTERED': 'stanchart',
    'DTB': 'dtb',
    'DTBBANK': 'dtb',
    'DTBKENYA': 'dtb',
    'IM': 'imbank',
    'IMBANK': 'imbank',
  };

  /// Maps a sender id to a short source key, or null when it is not a bank.
  static String? sourceFor(String? address) => _senders[
      (address ?? '').toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '')];

  /// Returns null when the message is not a recognised bank transaction.
  static MpesaTransaction? parse(String sender, String sms) {
    if (sourceFor(sender) == null) return null;

    final raw = sms.trim().replaceAll(RegExp(r'\s+'), ' ');
    final amount = _money(_amount.firstMatch(raw)?.group(1));
    if (amount == null) return null;

    final isTransferOut = _transferToMpesa.hasMatch(raw);
    final isTransferIn = _transferFromMpesa.hasMatch(raw);
    if (isTransferOut == isTransferIn) {
      // A transfer is only a transfer when it names M-Pesa in that direction.
      final debit = _debit.hasMatch(raw);
      final credit = _credit.hasMatch(raw);
      if (debit == credit) return null; // neither or both: do not guess
    }

    final type = isTransferOut || isTransferIn
        ? TxType.transfer
        : _debit.hasMatch(raw)
            ? TxType.withdraw
            : TxType.received;

    final ref = _reference.firstMatch(raw)?.group(1)?.toUpperCase();
    final ts = _parseDate(raw);
    final account = _account.firstMatch(raw)?.group(1);
    final balance = _money(_balance.firstMatch(raw)?.group(1));

    return MpesaTransaction(
      code: ref ?? _code(raw),
      type: type,
      amount: amount,
      balance: balance,
      counterparty: null,
      account: account,
      timestamp: ts,
      raw: raw,
    );
  }

  static String _code(String raw) {
    // Stable, short and unique enough for dedupe when the bank gives no ref.
    var hash = 0x811c9dc5;
    for (final unit in raw.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return 'B${hash.toRadixString(16).padLeft(8, '0').toUpperCase()}';
  }

  static DateTime? _parseDate(String raw) {
    final m = _date.firstMatch(raw);
    if (m == null) return null;
    final day = int.parse(m.group(1)!);
    final month = int.parse(m.group(2)!);
    var year = int.parse(m.group(3)!);
    if (year < 100) year += 2000;
    var hour = int.parse(m.group(4) ?? '0');
    var minute = int.parse(m.group(5) ?? '0');
    final ampm = m.group(6)?.toUpperCase();
    if (ampm == 'PM' && hour < 12) hour += 12;
    if (ampm == 'AM' && hour == 12) hour = 0;
    try {
      return DateTime(year, month, day, hour, minute);
    } on ArgumentError {
      return null;
    }
  }

  static double? _money(String? raw) {
    if (raw == null) return null;
    return double.tryParse(raw.replaceAll(',', ''));
  }
}
