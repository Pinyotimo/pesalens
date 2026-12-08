enum TxType {
  received,
  sent,
  paybill,
  till,
  withdraw,
  deposit,
  airtime,
  fuliza,
  transfer,
  unknown
}

class MpesaTransaction {
  final String code;
  final TxType type;
  final double amount;
  final double? balance;
  final double fee;
  final String? counterparty;
  final String? account;
  final DateTime? timestamp;
  final String raw;

  const MpesaTransaction({
    required this.code,
    required this.type,
    required this.amount,
    this.balance,
    this.fee = 0,
    this.counterparty,
    this.account,
    this.timestamp,
    required this.raw,
  });

  bool get isIncome => type == TxType.received || type == TxType.deposit;

  @override
  String toString() =>
      'MpesaTransaction($code, $type, $amount, fee: $fee, bal: $balance, '
      '$counterparty, acct: $account, $timestamp)';
}
