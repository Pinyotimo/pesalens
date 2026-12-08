import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/core/parser/mpesa_parser.dart';

void main() {
  test('received', () {
    final t = MpesaParser.parse(
        'SJK7XY12AB Confirmed. You have received Ksh1,500.00 from JOHN DOE 0712345678 on 20/11/26 at 3:45 PM. New M-PESA balance is Ksh2,340.50. Transaction cost, Ksh0.00.')!;
    expect(t.type, TxType.received);
    expect(t.amount, 1500);
    expect(t.counterparty, 'JOHN DOE');
    expect(t.balance, 2340.50);
    expect(t.timestamp, DateTime(2026, 11, 20, 15, 45));
  });

  test('sent to person', () {
    final t = MpesaParser.parse(
        'SJK7XY12AC Confirmed. Ksh500.00 sent to JANE DOE 0722123456 on 20/11/26 at 3:45 PM. New M-PESA balance is Ksh1,840.50. Transaction cost, Ksh7.00.')!;
    expect(t.type, TxType.sent);
    expect(t.fee, 7);
    expect(t.counterparty, 'JANE DOE');
  });

  test('paybill', () {
    final t = MpesaParser.parse(
        'SJK7XY12AD Confirmed. Ksh2,000.00 sent to KENYA POWER for account 12345678 on 20/11/26 at 9:05 AM. New M-PESA balance is Ksh1,000.00. Transaction cost, Ksh0.00.')!;
    expect(t.type, TxType.paybill);
    expect(t.account, '12345678');
    expect(t.timestamp!.hour, 9);
  });

  test('till', () {
    final t = MpesaParser.parse(
        'SJK7XY12AE Confirmed. Ksh350.00 paid to NAIVAS SUPERMARKET. on 20/11/26 at 12:10 PM.New M-PESA balance is Ksh650.00. Transaction cost, Ksh0.00.')!;
    expect(t.type, TxType.till);
    expect(t.counterparty, 'NAIVAS SUPERMARKET');
  });

  test('withdraw', () {
    final t = MpesaParser.parse(
        'SJK7XY12AF Confirmed. on 20/11/26 at 3:45 PM Withdraw Ksh1,000.00 from 123456 - MARY AGENT New M-PESA balance is Ksh500.00. Transaction cost, Ksh28.00.')!;
    expect(t.type, TxType.withdraw);
    expect(t.fee, 28);
  });

  test('airtime', () {
    final t = MpesaParser.parse(
        'SJK7XY12AG confirmed. You bought Ksh50.00 of airtime on 20/11/26 at 3:45 PM.New M-PESA balance is Ksh450.00. Transaction cost, Ksh0.00.')!;
    expect(t.type, TxType.airtime);
  });

  test('non-mpesa returns null', () {
    expect(MpesaParser.parse('Your OTP is 123456'), isNull);
  });

  test('dedupe by code', () {
    const m =
        'SJK7XY12AB Confirmed. You have received Ksh100.00 from A B 0712345678 on 20/11/26 at 3:45 PM. New M-PESA balance is Ksh100.00.';
    expect(MpesaParser.parseAll([m, m]).length, 1);
  });
}
