import '../../core/models/mpesa_transaction.dart';

class Categorizer {
  /// lowercase counterparty -> category (user-learned rules, highest priority)
  final Map<String, String> learned;
  Categorizer(this.learned);

  static const _keywords = <String, List<String>>{
    'Utilities': [
      'kenya power',
      'kplc',
      'nairobi water',
      'zuku',
      'faiba',
      'dstv',
      'gotv',
      'startimes',
      'safaricom home'
    ],
    'Groceries': [
      'naivas',
      'quickmart',
      'carrefour',
      'chandarana',
      'cleanshelf',
      'supermarket',
      'greengrocer',
      'butchery',
      'mama mboga'
    ],
    'Transport': [
      'uber',
      'bolt',
      'little cab',
      'matatu',
      'shell',
      'rubis',
      'total energies',
      'petrol',
      'fuel',
      'kenya railways',
      'sgr',
      'parking'
    ],
    'Eating Out': [
      'kfc',
      'java',
      'artcaffe',
      'pizza',
      'restaurant',
      'cafe',
      'chicken inn',
      'dominos',
      'glovo',
      'eatery'
    ],
    'Rent & Housing': ['rent', 'landlord', 'estate', 'caretaker'],
    'Health': [
      'pharmacy',
      'hospital',
      'clinic',
      'chemist',
      'nhif',
      'sha',
      'dental'
    ],
    'Education': ['school', 'university', 'college', 'helb', 'academy'],
    'Savings & Investments': [
      'm-shwari',
      'mshwari',
      'ziidi',
      'sacco',
      'mali',
      'etf',
      'stanbic',
      'ncba',
      'kcb mpesa'
    ],
    'Betting': [
      'sportpesa',
      'betika',
      'odibets',
      'mozzart',
      'betway',
      '1xbet',
      'betin'
    ],
    'Entertainment': [
      'netflix',
      'showmax',
      'spotify',
      'youtube',
      'cinema',
      'imax'
    ],
    'Shopping': ['jumia', 'kilimall', 'mall', 'boutique', 'shop'],
  };

  static final List<MapEntry<String, RegExp>> _compiled = [
    for (final e in _keywords.entries)
      MapEntry(
        e.key,
        RegExp('\\b(${e.value.map(RegExp.escape).join('|')})\\b',
            caseSensitive: false),
      )
  ];

  String categorize(MpesaTransaction tx) {
    final who = tx.counterparty?.toLowerCase();
    if (who != null && learned.containsKey(who)) return learned[who]!;

    switch (tx.type) {
      case TxType.airtime:
        return 'Airtime & Data';
      case TxType.fuliza:
        return 'Loans & Fuliza';
      case TxType.withdraw:
        return 'Cash Withdrawal';
      case TxType.deposit:
        return 'Cash Deposit';
      case TxType.transfer:
        return 'Internal Transfers';
      case TxType.received:
        return 'Income';
      default:
    }

    final haystack = '${tx.counterparty ?? ''} ${tx.account ?? ''}';
    for (final e in _compiled) {
      if (e.value.hasMatch(haystack)) return e.key;
    }

    if (tx.type == TxType.sent) return 'Personal Transfers';
    return 'Uncategorized';
  }
}
