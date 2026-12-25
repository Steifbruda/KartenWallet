import 'dart:convert';

import '../models/json_helpers.dart';
import '../models/loyalty_card.dart';

class BackupParseResult {
  final int schemaVersion;
  final List<LoyaltyCard> cards;

  const BackupParseResult({required this.schemaVersion, required this.cards});
}

class BackupValidator {
  static const int supportedSchemaVersion = 1;
  static const int maxRawChars = 20 * 1024 * 1024; // 20 MB Text-/Base64-Limit
  static const int maxCardsPerImport = 500;

  static BackupParseResult parseCardsBackup(String rawText) {
    var trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Bitte zuerst ein Backup einfügen.');
    }
    if (trimmed.length > maxRawChars) {
      throw const FormatException('Backup überschreitet das Größenlimit.');
    }

    if (!trimmed.startsWith('[') && !trimmed.startsWith('{')) {
      try {
        final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
        trimmed = utf8.decode(base64Decode(compact));
      } catch (_) {
        throw const FormatException('Ungültiges Backup-Paket.');
      }
      if (trimmed.length > maxRawChars) {
        throw const FormatException(
          'Entpacktes Backup überschreitet das Größenlimit.',
        );
      }
    }

    final decoded = jsonDecode(trimmed);
    var version = supportedSchemaVersion;
    final List<dynamic> rawList;

    if (decoded is List<dynamic>) {
      rawList = decoded;
    } else if (decoded is Map<String, dynamic>) {
      final rawVersion = decoded['schemaVersion'];
      if (rawVersion != null) {
        if (rawVersion is! int || rawVersion != supportedSchemaVersion) {
          throw FormatException(
            'Nicht unterstützte Schema-Version: $rawVersion',
          );
        }
        version = rawVersion;
      }

      if (decoded['cards'] is List<dynamic>) {
        rawList = decoded['cards'] as List<dynamic>;
      } else if (decoded.containsKey('name') || decoded.containsKey('number')) {
        rawList = [decoded];
      } else {
        throw const FormatException('Feld "cards" fehlt im Backup.');
      }
    } else {
      throw const FormatException('Ungültiges Backup-Format.');
    }

    if (rawList.isEmpty) {
      throw const FormatException('Keine Karten im Backup gefunden.');
    }
    if (rawList.length > maxCardsPerImport) {
      throw FormatException(
        'Zu viele Karten auf einmal (max. $maxCardsPerImport).',
      );
    }

    final cards = jsonMapList(rawList)
        .where((map) => (map['name'] as String?)?.trim().isNotEmpty == true)
        .map((map) {
          final card = LoyaltyCard.fromJson(map);
          if (card.offerUrl.isEmpty) return card;
          final safeUri = parseSafeBrochureUri(card.offerUrl);
          return safeUri == null
              ? card.copyWith(offerUrl: '')
              : card.copyWith(offerUrl: safeUri.toString());
        })
        .where(
          (c) =>
              c.name.trim().isNotEmpty &&
              (c.number.trim().isNotEmpty || c.hasImage),
        )
        .toList();

    if (cards.isEmpty) {
      throw const FormatException('Keine gültigen Karten im Backup enthalten.');
    }

    return BackupParseResult(schemaVersion: version, cards: cards);
  }

  static Uri? parseSafeBrochureUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return null;
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    return uri;
  }
}
