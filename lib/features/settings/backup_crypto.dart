import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'json_backup_format.dart';

/// Passphrase protection for JSON backups.
///
/// The backup text is encrypted with AES-256-GCM using a key derived from the
/// passphrase with PBKDF2-HMAC-SHA256 and a random salt. GCM authenticates the
/// data, so a wrong passphrase or any tampering is detected instead of
/// producing garbage. The result is a small JSON envelope that stores the salt,
/// nonce and iteration count, so the iteration count can be raised later
/// without breaking old files.
///
/// There is no recovery: a forgotten passphrase cannot be reset.
const String kEncryptedBackupFormat = 'pesa-planner-encrypted-backup';
const int kEncryptedBackupVersion = 1;

/// PBKDF2 work factor. Higher is slower to brute-force and slower to open.
/// Kept moderate because the Dart implementation runs on the phone's CPU.
const int kBackupKdfIterations = 200000;

/// File extension used for encrypted backups.
const String kEncryptedBackupExtension = 'pesabak';

const int _minPassphraseLength = 8;
final List<int> _aad =
    utf8.encode('$kEncryptedBackupFormat:$kEncryptedBackupVersion');

/// The file is an encrypted backup and no passphrase was supplied.
class EncryptedBackupException extends JsonBackupException {
  const EncryptedBackupException()
      : super('This backup is protected with a passphrase.');
}

/// The passphrase was wrong, or the file was altered.
class WrongPassphraseException extends JsonBackupException {
  const WrongPassphraseException()
      : super('Wrong passphrase, or the backup file is damaged.');
}

/// Why [passphrase] is unacceptable, or null when it is fine.
String? passphraseProblem(String passphrase) {
  if (passphrase.length < _minPassphraseLength) {
    return 'Use at least $_minPassphraseLength characters.';
  }
  return null;
}

/// True when [text] looks like an encrypted backup envelope.
bool isEncryptedBackup(String text) {
  final t = text.trimLeft();
  if (!t.startsWith('{')) return false;
  try {
    final decoded = jsonDecode(t);
    return decoded is Map && decoded['format'] == kEncryptedBackupFormat;
  } catch (_) {
    return false;
  }
}

/// Encrypts [plainJson] with [passphrase]. Runs the key derivation in an
/// isolate so the UI stays responsive.
Future<String> encryptBackupJson(
  String plainJson,
  String passphrase, {
  int iterations = kBackupKdfIterations,
}) {
  final problem = passphraseProblem(passphrase);
  if (problem != null) throw ArgumentError(problem);
  return Isolate.run(() => _encrypt(plainJson, passphrase, iterations));
}

/// Decrypts an envelope produced by [encryptBackupJson].
///
/// Throws [WrongPassphraseException] for a wrong passphrase or altered data,
/// and [JsonBackupException] for a file that is not a valid envelope.
Future<String> decryptBackupJson(String envelope, String passphrase) {
  return Isolate.run(() => _decrypt(envelope, passphrase));
}

Future<String> _encrypt(String plain, String passphrase, int iterations) async {
  final algorithm = AesGcm.with256bits();
  final kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  );
  final random = Random.secure();
  final salt = List<int>.generate(16, (_) => random.nextInt(256));
  final key =
      await kdf.deriveKeyFromPassword(password: passphrase, nonce: salt);
  final nonce = algorithm.newNonce();
  final box = await algorithm.encrypt(
    utf8.encode(plain),
    secretKey: key,
    nonce: nonce,
    aad: _aad,
  );
  return jsonEncode({
    'format': kEncryptedBackupFormat,
    'version': kEncryptedBackupVersion,
    'kdf': 'pbkdf2-hmac-sha256',
    'iterations': iterations,
    'salt': base64Encode(salt),
    'nonce': base64Encode(nonce),
    'ciphertext': base64Encode(box.cipherText),
    'mac': base64Encode(box.mac.bytes),
  });
}

Future<String> _decrypt(String envelope, String passphrase) async {
  final Map<String, Object?> root;
  final List<int> salt, nonce, cipherText, mac;
  final int iterations;
  try {
    final decoded = jsonDecode(envelope);
    if (decoded is! Map || decoded['format'] != kEncryptedBackupFormat) {
      throw const FormatException('not an encrypted backup');
    }
    root = Map<String, Object?>.from(decoded);
    final version = root['version'];
    if (version is! int || version > kEncryptedBackupVersion) {
      throw const JsonBackupException(
          'This encrypted backup was made by a newer version of the app.');
    }
    if (root['kdf'] != 'pbkdf2-hmac-sha256') {
      throw const FormatException('unknown key derivation');
    }
    final it = root['iterations'];
    // Reject absurd values so a crafted file cannot hang the app.
    if (it is! int || it < 1000 || it > 5000000) {
      throw const FormatException('bad iteration count');
    }
    iterations = it;
    salt = base64Decode(root['salt'] as String);
    nonce = base64Decode(root['nonce'] as String);
    cipherText = base64Decode(root['ciphertext'] as String);
    mac = base64Decode(root['mac'] as String);
  } on JsonBackupException {
    rethrow;
  } catch (_) {
    throw const JsonBackupException(
        'That encrypted backup is damaged or not a Pesa Planner file.');
  }

  final algorithm = AesGcm.with256bits();
  final kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  );
  final key =
      await kdf.deriveKeyFromPassword(password: passphrase, nonce: salt);
  try {
    final clear = await algorithm.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
      secretKey: key,
      aad: _aad,
    );
    return utf8.decode(clear);
  } on SecretBoxAuthenticationError {
    throw const WrongPassphraseException();
  }
}
