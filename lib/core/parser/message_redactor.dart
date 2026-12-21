/// Masks personal details in an SMS so it can be shared as a parser bug report.
///
/// This is best effort: it removes phone numbers, long digit runs (accounts,
/// ID numbers), account references and capitalised names after "from", "to",
/// "by" or "for". Amounts, dates, transaction codes and the message wording
/// are kept so the message shape stays useful. Always have the user review
/// the result before it leaves the device.
String redactSms(String sms) {
  var out = sms.trim().replaceAll(RegExp(r'\s+'), ' ');

  // Phone numbers, including the partly masked form M-Pesa uses (0712***345).
  out = out.replaceAll(
    RegExp(r'(?:\+?254|0)[17]\d[\d*\s]{5,9}\d'),
    '[phone]',
  );
  out = out.replaceAll(RegExp(r'\b\d{3,4}\*{2,}\d{2,4}\b'), '[phone]');

  // Account references: "for account X", "account no. 1234", "account x1234".
  out = out.replaceAllMapped(
    RegExp(
        r'(for account|account(?: no\.?| number)?)\s+(?!is\b)(x*[A-Za-z0-9\-]+)',
        caseSensitive: false),
    (m) => '${m.group(1)} [account]',
  );

  // Names: a run of Capitalised or UPPERCASE words after a linking word.
  out = out.replaceAllMapped(
    RegExp(r"\b(from|to|by|for)\s+(?!(?:Ksh|KES?)\b)"
        r"((?:(?!(?:Ksh|KES?)\b)[A-Z][A-Za-z'.&\-]*(?:\s+|$))+)"),
    (m) {
      final name = m.group(2)!.trim();
      if (_keepNames.contains(name.toUpperCase())) return m.group(0)!;
      final trailing = m.group(2)!.endsWith(' ') ? ' ' : '';
      return '${m.group(1)} [name]$trailing';
    },
  );

  // Any other long digit run (ID numbers, card or account numbers).
  out = out.replaceAll(RegExp(r'(?<![\d.,/])\d{6,}(?![\d/])'), '[number]');

  return out;
}

const _keepNames = <String>{
  'M-PESA',
  'MPESA',
  'M PESA',
  'SAFARICOM',
};
