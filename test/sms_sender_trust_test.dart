import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/parser/bank_parser.dart';
import 'package:mpesa_planner/features/import/sms_importer.dart';

void main() {
  test('only the M-Pesa sender name is trusted for M-Pesa messages', () {
    for (final ok in ['MPESA', 'M-PESA', 'mpesa ']) {
      expect(SmsImporter.isTrustedMpesaSender(ok), isTrue, reason: ok);
    }
    for (final bad in [
      null,
      '',
      '+254700000000',
      '22123',
      'SurePay',
      'M-PESA APP',
      'MPESAGLOBAL',
      'MPESA-PROMO',
    ]) {
      expect(SmsImporter.isTrustedMpesaSender(bad), isFalse, reason: '$bad');
    }
  });

  test('bank sender names match exactly', () {
    const real = {
      'Equity Bank': 'equity',
      'KCB': 'kcb',
      'CoopBank': 'coop',
      'NCBA_BANK': 'ncba',
      'Stanbic': 'stanbic',
      'FamilyBank': 'family',
    };
    real.forEach((name, source) {
      expect(BankParser.sourceFor(name), source, reason: name);
    });
    for (final bad in ['Coopbanktip', 'KCB_Info', 'FAKEKCB', 'IMBANK-News']) {
      expect(BankParser.sourceFor(bad), isNull, reason: bad);
    }
  });
}
