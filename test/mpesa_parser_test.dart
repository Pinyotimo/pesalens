import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/core/parser/mpesa_parser.dart';

String _fixture(String name) =>
    File('test/fixtures/parsers/$name').readAsStringSync().trim();

void _expectParsed(
  String fixture, {
  required TxType type,
  required double amount,
  required double fee,
  String? counterparty,
  String? account,
  double? balance,
  DateTime? timestamp,
  required String code,
}) {
  final t = MpesaParser.parse(_fixture(fixture));
  expect(t, isNotNull,
      reason: '$fixture should be a recognised M-Pesa message');
  expect(t!.type, type, reason: fixture);
  expect(t.amount, amount, reason: fixture);
  expect(t.fee, fee, reason: fixture);
  expect(t.counterparty, counterparty, reason: fixture);
  expect(t.account, account, reason: fixture);
  expect(t.balance, balance, reason: fixture);
  expect(t.timestamp, timestamp, reason: fixture);
  expect(t.code, code, reason: fixture);
}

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

  group('redacted fixtures', () {
    test('paybill', () {
      _expectParsed(
        'paybill.txt',
        type: TxType.paybill,
        amount: 2000,
        fee: 0,
        counterparty: 'TEST POWER',
        account: '12345678',
        balance: 1000,
        timestamp: DateTime(2026, 11, 20, 9, 5),
        code: 'FIXT000001',
      );
    });

    test('till', () {
      _expectParsed(
        'till.txt',
        type: TxType.till,
        amount: 350,
        fee: 0,
        counterparty: 'TEST SUPERMARKET',
        balance: 650,
        timestamp: DateTime(2026, 11, 20, 12, 10),
        code: 'FIXT000002',
      );
    });

    test('send with a trailing full stop after the recipient phone', () {
      _expectParsed(
        'send.txt',
        type: TxType.sent,
        amount: 500,
        fee: 7,
        counterparty: 'JANE DOE',
        balance: 1840.50,
        timestamp: DateTime(2026, 11, 20, 15, 45),
        code: 'FIXT000003',
      );
    });

    test('withdraw from an agent', () {
      _expectParsed(
        'withdraw.txt',
        type: TxType.withdraw,
        amount: 1000,
        fee: 28,
        counterparty: '123456 - MARY AGENT',
        balance: 500,
        timestamp: DateTime(2026, 11, 20, 15, 45),
        code: 'FIXT000004',
      );
    });

    test('balance with cents and a zero fee', () {
      _expectParsed(
        'balance.txt',
        type: TxType.received,
        amount: 10000,
        fee: 0,
        counterparty: 'M-PESA SALARY',
        balance: 12345.67,
        timestamp: DateTime(2026, 11, 20, 8, 30),
        code: 'FIXT000005',
      );
    });

    test('fee/charge with no balance line', () {
      _expectParsed(
        'fee_charge.txt',
        type: TxType.sent,
        amount: 1000,
        fee: 10,
        counterparty: 'JANE DOE',
        timestamp: DateTime(2026, 11, 20, 18, 15),
        code: 'FIXT000006',
      );
    });

    test('ambiguous message without a confirmation code stays unparsed', () {
      expect(MpesaParser.parse(_fixture('unknown.txt')), isNull);
    });
  });

  group('additional variants', () {
    test('send with the fee before the balance', () {
      _expectParsed(
        'send_fee_before_balance.txt',
        type: TxType.sent,
        amount: 1000,
        fee: 10,
        counterparty: 'JANE DOE',
        balance: 1840.50,
        timestamp: DateTime(2026, 11, 20, 18, 15),
        code: 'FIXT000007',
      );
    });

    test('paybill to a phone number keeps the account and no counterparty', () {
      _expectParsed(
        'paybill_phone_account.txt',
        type: TxType.paybill,
        amount: 1500,
        fee: 0,
        counterparty: null,
        account: '987654321',
        balance: 3000,
        timestamp: DateTime(2026, 11, 20, 10, 20),
        code: 'FIXT000008',
      );
    });

    test('till to a shop keeps the shop name', () {
      _expectParsed(
        'till_company.txt',
        type: TxType.till,
        amount: 450,
        fee: 0,
        counterparty: 'KAHOYA PHARMACY',
        balance: 2150,
        timestamp: DateTime(2026, 11, 20, 18, 0),
        code: 'FIXT000009',
      );
    });

    test('withdraw with a fee but no balance still parses cleanly', () {
      _expectParsed(
        'withdraw_no_balance.txt',
        type: TxType.withdraw,
        amount: 1000,
        fee: 28,
        counterparty: '123456 - MARY AGENT',
        balance: null,
        timestamp: DateTime(2026, 11, 20, 15, 45),
        code: 'FIXT000010',
      );
    });

    test('withdraw fee before the balance does not leak into the counterparty',
        () {
      _expectParsed(
        'withdraw_fee_before_balance.txt',
        type: TxType.withdraw,
        amount: 1000,
        fee: 28,
        counterparty: '123456 - MARY AGENT',
        balance: 500,
        timestamp: DateTime(2026, 11, 20, 15, 45),
        code: 'FIXT000011',
      );
    });

    test('received salary with cents and a cent balance', () {
      _expectParsed(
        'received_salary_cents.txt',
        type: TxType.received,
        amount: 20000,
        fee: 0,
        counterparty: 'M-PESA BONUS',
        balance: 25000.50,
        timestamp: DateTime(2026, 11, 20, 9, 30),
        code: 'FIXT000012',
      );
    });

    test('deposit fee before the balance does not leak into the counterparty',
        () {
      _expectParsed(
        'deposit_fee_before_balance.txt',
        type: TxType.deposit,
        amount: 1000,
        fee: 0,
        counterparty: 'JOHN DOE',
        balance: 1450,
        timestamp: DateTime(2026, 11, 20, 15, 45),
        code: 'FIXT000013',
      );
    });

    test('truncated message with a code but no date stays unparsed', () {
      expect(MpesaParser.parse(_fixture('ambiguous_no_date.txt')), isNull);
    });

    test('an OTP is not a transaction', () {
      expect(
        MpesaParser.parse('Your OTP is 483920. Do not share this with anyone.'),
        isNull,
      );
    });
  });

  test('deposit counterparty stops at the timestamp', () {
    final t = MpesaParser.parse(
        'SJK7XY12AH Confirmed. Give Ksh1,000.00 cash to JOHN DOE 0712345678 on '
        '20/11/26 at 3:45 PM. New M-PESA balance is Ksh1,450.00. '
        'Transaction cost, Ksh0.00.')!;
    expect(t.type, TxType.deposit);
    expect(t.counterparty, 'JOHN DOE');
    expect(t.amount, 1000);
    expect(t.timestamp, DateTime(2026, 11, 20, 15, 45));
  });

  test('a full stop after a recipient phone is not kept', () {
    final t = MpesaParser.parse(
        'SJK7XY12AC Confirmed. Ksh500.00 sent to JANE DOE 0722123456. on '
        '20/11/26 at 3:45 PM. New M-PESA balance is Ksh1,840.50. '
        'Transaction cost, Ksh7.00.')!;
    expect(t.counterparty, 'JANE DOE');
  });

  test('a full stop after a paybill account is not kept', () {
    final t = MpesaParser.parse(
        'SJK7XY12AD Confirmed. Ksh2,000.00 sent to TEST POWER for account '
        '12345678. on 20/11/26 at 9:05 AM. New M-PESA balance is Ksh1,000.00. '
        'Transaction cost, Ksh0.00.')!;
    expect(t.account, '12345678');
  });

  test('a phone-only counterparty is null rather than an empty string', () {
    final t = MpesaParser.parse(
        'SJK7XY12AC Confirmed. Ksh500.00 sent to 0722123456 on '
        '20/11/26 at 3:45 PM. New M-PESA balance is Ksh1,840.50. '
        'Transaction cost, Ksh7.00.')!;
    expect(t.counterparty, isNull);
  });

  test('a standalone balance notification is not a transaction', () {
    expect(MpesaParser.parse('New M-PESA balance is Ksh2,000.00.'), isNull);
    expect(
      MpesaParser.parse('M-PESA: Your M-PESA balance is Ksh 2,000.00. '
          'Transaction cost, Ksh0.00.'),
      isNull,
    );
  });
}
