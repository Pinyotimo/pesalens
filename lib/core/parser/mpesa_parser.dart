import '../models/mpesa_transaction.dart';

class MpesaParser {
  static const _amt = r'Ksh\.?\s?([\d,]+(?:\.\d{2})?)';

  static final _code =
      RegExp(r'^\s*([A-Z0-9]{10})\s+confirmed', caseSensitive: false);
  static final _date = RegExp(
      r'(\d{1,2})/(\d{1,2})/(\d{2,4})\s+at\s+(\d{1,2}):(\d{2})\s?([AP]M)',
      caseSensitive: false);
  static final _balance =
      RegExp('New M-PESA balance is $_amt', caseSensitive: false);
  static final _fee =
      RegExp('Transaction (?:cost|fee),\\s*$_amt', caseSensitive: false);

  static final _airtime =
      RegExp('bought $_amt of airtime', caseSensitive: false);
  static final _fuliza = RegExp(
      'Fuliza M-PESA amount is $_amt(?:.*?Interest charged $_amt)?',
      caseSensitive: false,
      dotAll: true);
  // The counterparty ends at the balance line or a fee line, so a fee or a
  // missing balance never leaks into the name. A withdraw message may omit
  // the balance line; without either terminator it stays unparsed.
  static final _withdraw = RegExp(
      'Withdraw $_amt from\\s+(.+?)'
      '(?:\\s+(?:New M-PESA|Transaction cost|Transaction fee))',
      caseSensitive: false,
      dotAll: true);
  static final _deposit = RegExp(
      'Give $_amt cash to\\s+(.+?)(?:\\s+on\\s+\\d|\\s+New M-PESA)',
      caseSensitive: false,
      dotAll: true);
  static final _received = RegExp('received $_amt from\\s+(.+?)\\s+on\\s+\\d',
      caseSensitive: false, dotAll: true);
  static final _till = RegExp('$_amt paid to\\s+(.+?)\\.?\\s*on\\s+\\d',
      caseSensitive: false, dotAll: true);
  static final _paybill = RegExp(
      '$_amt sent to\\s+(.+?)\\s+for account\\s+(\\S+)\\s+on\\s+\\d',
      caseSensitive: false,
      dotAll: true);
  static final _sent = RegExp('$_amt sent to\\s+(.+?)\\s+on\\s+\\d',
      caseSensitive: false, dotAll: true);

  static final _phoneTail = RegExp(r'\s*(\+?254|0)?[\d*]{8,12}$');

  /// Punctuation and whitespace that never belong at the end of a party name
  /// or an account number (e.g. the dot before "on 20/11/26").
  static final _trailingSep = RegExp(r'[.,;:\s]+$');

  /// Returns null if the message is not a recognised M-Pesa transaction.
  static MpesaTransaction? parse(String sms) {
    final raw = sms.trim().replaceAll(RegExp(r'\s+'), ' ');
    final code = _code.firstMatch(raw)?.group(1)?.toUpperCase();
    if (code == null) return null;

    final balance = _money(_balance.firstMatch(raw)?.group(1));
    final fee = _money(_fee.firstMatch(raw)?.group(1)) ?? 0;
    final ts = _parseDate(raw);

    MpesaTransaction make(TxType t, double amount,
            {String? who, String? account, double? feeOverride}) =>
        MpesaTransaction(
          code: code,
          type: t,
          amount: amount,
          balance: balance,
          fee: feeOverride ?? fee,
          counterparty: _clean(who),
          account: account?.replaceAll(_trailingSep, ''),
          timestamp: ts,
          raw: raw,
        );

    Match? m;

    if ((m = _airtime.firstMatch(raw)) != null) {
      return make(TxType.airtime, _money(m?.group(1))!, who: 'Airtime');
    }
    if ((m = _fuliza.firstMatch(raw)) != null) {
      return make(TxType.fuliza, _money(m!.group(1))!,
          who: 'Fuliza', feeOverride: _money(m.group(2)) ?? 0);
    }
    if ((m = _withdraw.firstMatch(raw)) != null) {
      return make(TxType.withdraw, _money(m!.group(1))!, who: m.group(2));
    }
    if ((m = _deposit.firstMatch(raw)) != null) {
      return make(TxType.deposit, _money(m!.group(1))!, who: m.group(2));
    }
    if ((m = _received.firstMatch(raw)) != null) {
      return make(TxType.received, _money(m!.group(1))!, who: m.group(2));
    }
    if ((m = _till.firstMatch(raw)) != null) {
      return make(TxType.till, _money(m!.group(1))!, who: m.group(2));
    }
    if ((m = _paybill.firstMatch(raw)) != null) {
      return make(TxType.paybill, _money(m!.group(1))!,
          who: m.group(2), account: m.group(3));
    }
    if ((m = _sent.firstMatch(raw)) != null) {
      return make(TxType.sent, _money(m!.group(1))!, who: m.group(2));
    }
    return null; // store as "unparsed" upstream so nothing is silently lost
  }

  /// Parse many messages, dedupe by transaction code.
  static List<MpesaTransaction> parseAll(Iterable<String> messages) {
    final seen = <String>{};
    final out = <MpesaTransaction>[];
    for (final s in messages) {
      final tx = parse(s);
      if (tx != null && seen.add(tx.code)) out.add(tx);
    }
    return out;
  }

  static double? _money(String? s) =>
      s == null ? null : double.tryParse(s.replaceAll(',', ''));

  /// Strips a trailing phone/masked number and punctuation so a recipient is
  /// never stored as a bare number or with a trailing full stop.
  static String? _clean(String? s) {
    if (s == null) return null;
    var v = s.replaceAll(_trailingSep, '').replaceAll(_phoneTail, '');
    v = v.replaceAll(_trailingSep, '').trim();
    return v.isEmpty ? null : v;
  }

  static DateTime? _parseDate(String raw) {
    final m = _date.firstMatch(raw);
    if (m == null) return null;
    final d = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    var y = int.parse(m.group(3)!);
    if (y < 100) y += 2000;
    var h = int.parse(m.group(4)!) % 12;
    final min = int.parse(m.group(5)!);
    if (m.group(6)!.toUpperCase() == 'PM') h += 12;
    return DateTime(y, mo, d, h, min);
  }
}
