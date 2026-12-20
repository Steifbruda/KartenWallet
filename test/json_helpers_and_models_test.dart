import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:karten_wallet/data/backup_validator.dart';
import 'package:karten_wallet/models/json_helpers.dart';
import 'package:karten_wallet/models/loyalty_card.dart';

void main() {
  group('json_helpers', () {
    test('jsonMapList filtert ungueltige Eintraege und wandelt Maps um', () {
      final source = <dynamic>[
        {'id': 1, 'name': 'dm'},
        'kein-map',
        42,
      ];

      final result = jsonMapList(source);
      expect(result.length, 1);
      expect(result.first['name'], 'dm');
    });

    test('decodeJsonList liefert bei leerem oder kaputtem JSON leere Liste', () {
      expect(decodeJsonList<String>(null, (j) => j.toString()), isEmpty);
      expect(decodeJsonList<String>('', (j) => j.toString()), isEmpty);
      expect(decodeJsonList<String>('{kaputt', (j) => j.toString()), isEmpty);
    });
  });

  group('LoyaltyCard', () {
    test('fromJson und toJson erhalten Felder und Bildreferenzen', () {
      final card = LoyaltyCard(
        id: 7,
        name: 'Payback',
        number: '2401234567890',
        format: 'EAN13',
        colorHex: '#0046AA',
        category: 'Bonusprogramme',
        imageBase64: 'card_img:card_7_front.jpg',
        isFavorite: true,
        usageCount: 3,
      );

      final decoded = LoyaltyCard.fromJson(jsonDecode(jsonEncode(card.toJson())));
      expect(decoded.id, 7);
      expect(decoded.name, 'Payback');
      expect(decoded.imageBase64, 'card_img:card_7_front.jpg');
      expect(decoded.isFavorite, isTrue);
      expect(decoded.usageCount, 3);
    });
  });

  group('BackupValidator', () {
    test('lehnt nicht unterstuetzte Schema-Version ab', () {
      final payload = jsonEncode({
        'schemaVersion': 99,
        'cards': [
          {'id': 1, 'name': 'Lidl Plus', 'number': '70561234567890'},
        ],
      });

      expect(
        () => BackupValidator.parseCardsBackup(payload),
        throwsA(isA<FormatException>()),
      );
    });

    test('akzeptiert gueltige http/https-Prospekt-URLs', () {
      expect(BackupValidator.parseSafeBrochureUri('https://example.com/deals'), isNotNull);
      expect(BackupValidator.parseSafeBrochureUri('http://example.com/deals'), isNotNull);
      expect(BackupValidator.parseSafeBrochureUri('javascript:alert(1)'), isNull);
    });
  });
}