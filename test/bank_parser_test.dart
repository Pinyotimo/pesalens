import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/parser/bank_parser.dart';

void main() {
  group('sender mapping', () {
    test('maps the four bank sender ids', () {
      expect(BankParser.sourceFor('EQUITYBANK'), 'equity');
      expect(BankParser.sourceFor('+254700000000'), isNull);
      expect(BankParser.sourceFor('KCB'), 'kcb');
      expect(BankParser.sourceFor('COOPBANK'), 'coop');
      expect(BankParser.sourceFor('NCBA'), 'ncba');
      expect(BankParser.sourceFor(null), isNull);
    });

    test('does not trust names that only contain a bank name', () {
      expect(BankParser.sourceFor('EQUITYBANKER'), isNull);
      expect(BankParser.sourceFor('NOTAKCB'), isNull);
    });
  });

  test('parses an equity debit with account, ref, time and balance', () {
    final tx = BankParser.parse(
        'EQUITYBANK',
        'Equity Bank: Your account x1234 has been debited by Ksh 1,200.00 '
            'on 12/12/2026 at 14:02. Ref: EQB8K2M1X. '
            'Available balance Ksh 45,000.00.');

    expect(tx, isNotNull);
    expect(tx!.type.name, 'withdraw');
    expect(tx.amount, 1200);
    expect(tx.code, 'EQB8K2M1X');
    expect(tx.account, '1234');
    expect(tx.balance, 45000);
    expect(tx.timestamp, DateTime(2026, 12, 12, 14, 2));
  });

  test('parses a salary credit as income', () {
    final tx = BankParser.parse(
        'EQUITYBANK',
        'Equity Bank: You have received Ksh 25,000 into your account. '
            'Ref: EQB7ZZ00. Dated 12/12/2026.');

    expect(tx, isNotNull);
    expect(tx!.type.name, 'received');
    expect(tx.amount, 25000);
    expect(tx.timestamp, DateTime(2026, 12, 12));
  });

  test('parses a transfer to M-Pesa as a transfer, not spending', () {
    final tx = BankParser.parse(
        'KCB',
        'KCB: Transfer to M-PESA of Ksh 3,000 successful. '
            'Ref KCB44T9. 12/12/2026 09:15');

    expect(tx, isNotNull);
    expect(tx!.type.name, 'transfer');
    expect(tx.amount, 3000);
    expect(tx.code, 'KCB44T9');
    expect(tx.timestamp, DateTime(2026, 12, 12, 9, 15));
  });

  test('parses a cooperative ATM withdrawal', () {
    final tx = BankParser.parse(
        'COOPBANK',
        'COOPBANK: ATM withdrawal Ksh 1,000 on 03/01/2027 at 08:40. '
            'Ref COOP77AB. Balance Ksh 10,000.');

    expect(tx, isNotNull);
    expect(tx!.type.name, 'withdraw');
    expect(tx.amount, 1000);
    expect(tx.balance, 10000);
    expect(tx.timestamp, DateTime(2027, 1, 3, 8, 40));
  });

  test('parses an NCBA deposit and a 12-hour time', () {
    final tx = BankParser.parse('NCBA',
        'NCBA: Deposit credited Ksh 800.00 on 01/02/2027. Ref NCBA12CD.');

    expect(tx, isNotNull);
    expect(tx!.type.name, 'received');
    expect(tx.amount, 800);
    expect(tx.timestamp, DateTime(2027, 2, 1));

    final evening = BankParser.parse(
        'KCB', 'KCB: debited Ksh 500 on 05/05/2026 at 10:30 PM. Ref KCB9ZZ01.');
    expect(evening, isNotNull);
    expect(evening!.timestamp, DateTime(2026, 5, 5, 22, 30));
  });

  test('falls back to a stable hash when the bank gives no reference', () {
    final body = 'Equity Bank: debited Ksh 100 on 12/12/2026.';
    final a = BankParser.parse('EQUITYBANK', body);
    final b = BankParser.parse('EQUITYBANK', body);

    expect(a, isNotNull);
    expect(a!.code, startsWith('B'));
    expect(a.code, b!.code);
    expect(a.type.name, 'withdraw');
    expect(a.amount, 100);
  });

  test('rejects non-bank senders and unrecognised bodies', () {
    expect(
        BankParser.parse('SAFARICOM', 'Ksh 100 debited. Ref X12345.'), isNull);
    expect(
        BankParser.parse('EQUITYBANK', 'Your statement is ready. Ref X12345.'),
        isNull);
    expect(
        BankParser.parse('EQUITYBANK', 'Equity Bank: Ksh 500 statement fee.'),
        isNull);
  });
}
