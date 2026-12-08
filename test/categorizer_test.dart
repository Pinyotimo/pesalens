import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/features/categorize/categorizer.dart';

MpesaTransaction tx(TxType type, String? who) {
  return MpesaTransaction(
    code: '1234567890',
    type: type,
    amount: 100,
    counterparty: who,
    raw: 'raw',
  );
}

void main() {
  test('internal transfers get their own category', () {
    expect(
      Categorizer(const {}).categorize(tx(TxType.transfer, 'EQUITY BANK')),
      'Internal Transfers',
    );
  });

  test('a learned rule still wins over the transfer type', () {
    final categorizer = Categorizer({'equity bank': 'Bank Fees'});
    expect(
      categorizer.categorize(tx(TxType.transfer, 'EQUITY BANK')),
      'Bank Fees',
    );
  });
}
