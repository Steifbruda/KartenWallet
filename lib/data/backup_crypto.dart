import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

class BackupCrypto {
  static const int _defaultIterations = 120000;
  static const int _minIterations = 10000;
  static const int _maxIterations = 1000000;
  static const int _saltBytes = 16;
  static const int _nonceBytes = 12;

  static final AesGcm _aesGcm = AesGcm.with256bits();

  static List<int> _randomBytes(int length) {
    final rng = Random.secure();
    return List<int>.generate(length, (_) => rng.nextInt(256));
  }

  /// Prüft, ob [rawText] (JSON oder Base64-Paket) ein verschlüsseltes Backup ist.
  static bool isEncryptedBackup(String rawText) {
    final map = _tryDecodeEnvelope(rawText);
    return map != null && map['encrypted'] == true;
  }

  static Map<String, dynamic>? _tryDecodeEnvelope(String rawText) {
    var trimmed = rawText.trim();
    if (trimmed.isEmpty) return null;
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) {
      try {
        trimmed = utf8.decode(base64Decode(trimmed));
      } catch (_) {
        return null;
      }
    }
    try {
      final decoded = jsonDecode(trimmed);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static Future<String> encryptPayload(
    String plainJson,
    String password, {
    int iterations = _defaultIterations,
  }) async {
    if (password.isEmpty) {
      throw const FormatException('Passwort darf nicht leer sein.');
    }

    final salt = _randomBytes(_saltBytes);
    final nonce = _randomBytes(_nonceBytes);
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final secretKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );

    final secretBox = await _aesGcm.encrypt(
      utf8.encode(plainJson),
      secretKey: secretKey,
      nonce: nonce,
    );

    return const JsonEncoder.withIndent('  ').convert({
      'app': 'KartenWallet',
      'schemaVersion': 1,
      'encrypted': true,
      'kdf': 'pbkdf2-hmac-sha256',
      'iterations': iterations,
      'cipher': 'aes-256-gcm',
      'salt': base64Encode(salt),
      'nonce': base64Encode(secretBox.nonce),
      'ciphertext': base64Encode(secretBox.cipherText),
      'mac': base64Encode(secretBox.mac.bytes),
    });
  }

  static Future<String> decryptPayload(String rawText, String password) async {
    if (password.isEmpty) {
      throw const FormatException('Bitte das Backup-Passwort eingeben.');
    }

    final envelope = _tryDecodeEnvelope(rawText);
    if (envelope == null || envelope['encrypted'] != true) {
      throw const FormatException('Kein verschlüsseltes Backup-Format.');
    }

    if (envelope['cipher'] != 'aes-256-gcm' ||
        envelope['kdf'] != 'pbkdf2-hmac-sha256') {
      throw const FormatException(
        'Nicht unterstütztes Verschlüsselungsformat.',
      );
    }

    final rawIterations = envelope['iterations'];
    if (rawIterations is! int ||
        rawIterations < _minIterations ||
        rawIterations > _maxIterations) {
      throw const FormatException('Ungültige KDF-Parameter im Backup.');
    }

    final List<int> salt;
    final List<int> nonce;
    final List<int> cipherText;
    final List<int> macBytes;
    try {
      salt = base64Decode(envelope['salt'] as String);
      nonce = base64Decode(envelope['nonce'] as String);
      cipherText = base64Decode(envelope['ciphertext'] as String);
      macBytes = base64Decode(envelope['mac'] as String);
    } catch (_) {
      throw const FormatException('Verschlüsseltes Backup ist beschädigt.');
    }

    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: rawIterations,
      bits: 256,
    );
    final secretKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );

    try {
      final clearBytes = await _aesGcm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: secretKey,
      );
      return utf8.decode(clearBytes);
    } on SecretBoxAuthenticationError {
      throw const FormatException(
        'Falsches Passwort oder beschädigtes Backup.',
      );
    } catch (_) {
      throw const FormatException('Backup konnte nicht entschlüsselt werden.');
    }
  }
}
