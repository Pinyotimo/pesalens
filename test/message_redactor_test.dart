import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/parser/bank_parser.dart';
import 'package:mpesa_planner/core/parser/message_redactor.dart';

void main() {
  group('redactSms', () {
    test('masks the counterparty name and phone but keeps shape', () {
      final out =
          redactSms('QK12ABC345 Confirmed. Ksh1,500.00 sent to JOHN KAMAU DOE '
              '0712345678 on 12/12/26 at 2:02 PM. New M-PESA balance is '
              'Ksh4,200.00.');
      expect(out, isNot(contains('JOHN')));
      expect(out, isNot(contains('0712345678')));
      expect(out, contains('QK12ABC345'));
      expect(out, contains('Ksh1,500.00'));
      expect(out, contains('12/12/26 at 2:02 PM'));
      expect(out, contains('Ksh4,200.00'));
    });

    test('masks +254 and partly masked phone numbers', () {
      expect(redactSms('from +254712345678 today'), isNot(contains('254712')));
      expect(redactSms('from 0712***345 today'), isNot(contains('0712***')));
    });

    test('masks paybill account references', () {
      final out = redactSms('Ksh200.00 sent to KPLC PREPAID for account '
          '14201234567 on 1/1/26 at 9:00 AM.');
      expect(out, isNot(contains('14201234567')));
      expect(out, contains('for account [account]'));
    });

    test('masks bank account numbers', () {
      final out =
          redactSms('Your account x1234 has been debited by Ksh 1,200.00');
      expect(out, isNot(contains('1234')));
      expect(out, contains('Ksh 1,200.00'));
    });

    test('keeps M-PESA and Safaricom wording', () {
      final out = redactSms('Transfer to M-PESA of Ksh 3,000 successful.');
      expect(out, contains('to M-PESA'));
    });

    test('masks long digit runs but not amounts or dates', () {
      final out = redactSms('ID 12345678 Ksh1,234,567.00 on 12/12/2026');
      expect(out, isNot(contains('12345678')));
      expect(out, contains('Ksh1,234,567.00'));
      expect(out, contains('12/12/2026'));
    });
  });

  group('more bank senders', () {
    test('maps new sender ids', () {
      expect(BankParser.sourceFor('Stanbic'), 'stanbic');
      expect(BankParser.sourceFor('ABSA'), 'absa');
      expect(BankParser.sourceFor('FamilyBank'), 'family');
      expect(BankParser.sourceFor('StanChart'), 'stanchart');
      expect(BankParser.sourceFor('DTB'), 'dtb');
      expect(BankParser.sourceFor('I&M'), 'imbank');
    });

    test('short ids do not match inside other words', () {
      expect(BankParser.sourceFor('TIMEBOX'), isNull);
      expect(BankParser.sourceFor('MYDTBX'), isNull);
    });

    test('parses a generic debit from a new sender', () {
      final tx = BankParser.parse(
          'ABSA',
          'ABSA: Your account x4321 has been debited by Ksh 800.00 '
              'on 05/12/2026 at 10:10. Ref: ABS99K2L. '
              'Available balance Ksh 9,000.00.');
      expect(tx, isNotNull);
      expect(tx!.type.name, 'withdraw');
      expect(tx.amount, 800);
      expect(tx.code, 'ABS99K2L');
    });
  });
}
