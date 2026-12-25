import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'backup_crypto_runner_stub.dart'
    if (dart.library.isolate) 'backup_crypto_runner_io.dart';
import 'backup_validator.dart';

class BackupCrypto {
  static const int _defaultIterations = 120000;
  static const int _minIterations = 10000;
  static const int _maxIterations = 1000000;
  static const int _saltBytes = 16;
  static const int _nonceBytes = 12;

  static List<int> _randomBytes(int length) {
    final rng = Random.secure();
    return List<int>.generate(length, (_) => rng.nextInt(256));
  }

  /// Schnelle, nicht-blockierende Prüfung für TextField.onChanged (auch bei
  /// mehreren MB großen Backups). Dekodiert maximal den Header-Anfang.
  static bool looksLikeEncryptedBackup(String rawText) {
    final trimmed = rawText.trimLeft();
    if (trimmed.isEmpty) return false;

    if (trimmed.startsWith('{')) {
      final header = trimmed.length > 512 ? trimmed.substring(0, 512) : trimmed;
      return RegExp(r'"encrypted"\s*:\s*true').hasMatch(header);
    }
    if (trimmed.startsWith('[')) return false;

    // Base64-Paket: nur die ersten 384 Base64-Zeichen (288 Bytes) prüfen.
    final buf = StringBuffer();
    for (var i = 0; i < trimmed.length && buf.length < 384; i++) {
      final code = trimmed.codeUnitAt(i);
      if (code <= 32) continue;
      buf.writeCharCode(code);
    }
    final prefix = buf.toString();
    final alignedLen = (prefix.length ~/ 4) * 4;
    if (alignedLen < 16) return false;
    try {
      final bytes = base64Decode(prefix.substring(0, alignedLen));
      final header = utf8.decode(bytes, allowMalformed: true);
      return RegExp(r'"encrypted"\s*:\s*true').hasMatch(header);
    } catch (_) {
      return false;
    }
  }

  /// Prüft exakt, ob [rawText] (JSON oder Base64-Paket) ein verschlüsseltes Backup ist.
  static bool isEncryptedBackup(String rawText) {
    final map = _tryDecodeEnvelope(rawText);
    return map != null && map['encrypted'] == true;
  }

  static Map<String, dynamic>? _tryDecodeEnvelope(String rawText) {
    var trimmed = rawText.trim();
    if (trimmed.isEmpty || trimmed.length > BackupValidator.maxRawChars) {
      return null;
    }
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) {
      try {
        final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
        if (compact.isEmpty || compact.length > BackupValidator.maxRawChars) {
          return null;
        }
        trimmed = utf8.decode(base64Decode(compact));
      } catch (_) {
        return null;
      }
      if (trimmed.length > BackupValidator.maxRawChars) {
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
    if (plainJson.length > BackupValidator.maxRawChars) {
      throw const FormatException('Backup überschreitet das Größenlimit.');
    }

    return runCryptoTask(
      () => _encryptSyncWorker(plainJson, password, iterations),
    );
  }

  static Future<String> _encryptSyncWorker(
    String plainJson,
    String password,
    int iterations,
  ) async {
    final salt = _randomBytes(_saltBytes);
    final nonce = _randomBytes(_nonceBytes);
    final aesGcm = AesGcm.with256bits();
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final secretKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );

    final secretBox = await aesGcm.encrypt(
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
    if (rawText.trim().length > BackupValidator.maxRawChars) {
      throw const FormatException('Backup überschreitet das Größenlimit.');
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

    return runCryptoTask(
      () => _decryptSyncWorker(
        password: password,
        iterations: rawIterations,
        salt: salt,
        nonce: nonce,
        cipherText: cipherText,
        macBytes: macBytes,
      ),
    );
  }

  static Future<String> _decryptSyncWorker({
    required String password,
    required int iterations,
    required List<int> salt,
    required List<int> nonce,
    required List<int> cipherText,
    required List<int> macBytes,
  }) async {
    final aesGcm = AesGcm.with256bits();
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final secretKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );

    try {
      final clearBytes = await aesGcm.decrypt(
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
