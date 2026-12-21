import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/settings/export_backup.dart';
import 'package:mpesa_planner/features/settings/json_backup.dart';

// A low iteration count keeps the tests fast; the format stores it, so the
// production value is exercised by the default-iterations test below.
const _fast = 1000;

void main() {
  group('encrypt / decrypt', () {
    test('round-trips text and hides the content', () async {
      const plain = '{"secret":"NAIVAS 1,200"}';
      final env =
          await encryptBackupJson(plain, 'correct horse', iterations: _fast);
      expect(env, isNot(contains('NAIVAS')));
      expect(isEncryptedBackup(env), isTrue);
      expect(isEncryptedBackup(plain), isFalse);
      expect(await decryptBackupJson(env, 'correct horse'), plain);
    });

    test('a wrong passphrase is rejected, not decoded as garbage', () async {
      final env =
          await encryptBackupJson('hello', 'correct horse', iterations: _fast);
      await expectLater(decryptBackupJson(env, 'wrong passphrase'),
          throwsA(isA<WrongPassphraseException>()));
    });

    test('tampering with the ciphertext is detected', () async {
      final env = await encryptBackupJson('hello world', 'correct horse',
          iterations: _fast);
      final map = jsonDecode(env) as Map<String, dynamic>;
      final bytes = base64Decode(map['ciphertext'] as String);
      bytes[0] ^= 0x01;
      map['ciphertext'] = base64Encode(bytes);
      await expectLater(decryptBackupJson(jsonEncode(map), 'correct horse'),
          throwsA(isA<WrongPassphraseException>()));
    });

    test('each encryption uses a fresh salt and nonce', () async {
      final a = jsonDecode(
              await encryptBackupJson('x', 'passphrase1', iterations: _fast))
          as Map;
      final b = jsonDecode(
              await encryptBackupJson('x', 'passphrase1', iterations: _fast))
          as Map;
      expect(a['salt'], isNot(b['salt']));
      expect(a['nonce'], isNot(b['nonce']));
      expect(a['ciphertext'], isNot(b['ciphertext']));
    });

    test('short passphrases and hostile envelopes are refused', () async {
      expect(passphraseProblem('short'), isNotNull);
      expect(passphraseProblem('long enough'), isNull);
      expect(() => encryptBackupJson('x', 'short'), throwsArgumentError);

      final env =
          await encryptBackupJson('x', 'passphrase1', iterations: _fast);
      final map = jsonDecode(env) as Map<String, dynamic>;
      map['iterations'] = 2000000000; // would hang the app if honoured
      await expectLater(decryptBackupJson(jsonEncode(map), 'passphrase1'),
          throwsA(isA<JsonBackupException>()));
      await expectLater(decryptBackupJson('{"format":"nope"}', 'passphrase1'),
          throwsA(isA<JsonBackupException>()));
    });

    test('the production work factor works and stays in a sane time', () async {
      final sw = Stopwatch()..start();
      final env = await encryptBackupJson('data', 'passphrase1');
      expect(await decryptBackupJson(env, 'passphrase1'), 'data');
      sw.stop();
      // Not an assertion on speed (varies by machine); printed for reference.
      // ignore: avoid_print
      print('PBKDF2 $kBackupKdfIterations: encrypt+decrypt '
          '${sw.elapsedMilliseconds} ms on this machine');
    });
  });

  group('backup integration', () {
    test('an encrypted export restores only with the passphrase', () async {
      final db = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      await db.addTransaction(
        MpesaTransaction(
          code: 'E1',
          type: TxType.sent,
          amount: 500,
          counterparty: 'PRIVATE PAYEE',
          timestamp: DateTime(2026, 12, 1),
          raw: 'raw',
        ),
        'Groceries',
        DateTime(2026, 12, 1),
      );
      await db.addGoal('Secret goal', 1000);
      final dir = await Future.value(
          (await Directory.systemTemp.createTemp('mpesa_enc_')));
      addTearDown(() => dir.delete(recursive: true));

      final exported = await writeFilteredJsonExport(db,
          directory: dir.path, passphrase: 'a good passphrase');
      expect(exported.file.path, endsWith('.$kEncryptedBackupExtension'));
      expect(exported.format, 'Encrypted JSON');
      final text = await exported.file.readAsString();
      expect(text, isNot(contains('PRIVATE PAYEE')));
      expect(text, isNot(contains('Secret goal')));

      const decoder = JsonBackupDecoder();
      await expectLater(
          decoder.decode(text), throwsA(isA<EncryptedBackupException>()));
      await expectLater(decoder.decode(text, passphrase: 'not the passphrase'),
          throwsA(isA<WrongPassphraseException>()));

      final root = await decoder.decode(text, passphrase: 'a good passphrase');
      final target = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(target.close);
      final r = await applyJsonBackup(target, root, mode: RestoreMode.merge);
      expect(r.addedTransactions, 1);
      expect(r.addedGoals, 1);
    });

    test('an unencrypted export is unchanged', () async {
      final db = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final dir = await Directory.systemTemp.createTemp('mpesa_plain_');
      addTearDown(() => dir.delete(recursive: true));
      final exported = await writeFilteredJsonExport(db, directory: dir.path);
      expect(exported.file.path, endsWith('.json'));
      final root = await const JsonBackupDecoder()
          .decode(await exported.file.readAsString());
      expect(root['format'], kJsonBackupFormat);
    });
  });
}
