import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:karten_wallet/data/backup_validator.dart';
import 'package:karten_wallet/models/brochure_item.dart';
import 'package:karten_wallet/models/json_helpers.dart';
import 'package:karten_wallet/models/loyalty_card.dart';
import 'package:karten_wallet/models/shopping_item.dart';

void main() {
  group('decodeJsonList', () {
    test('dekodiert gültige JSON-Listen und ignoriert defekte Einträge', () {
      final raw = jsonEncode([
        {'id': 1, 'name': 'Payback', 'number': '2401234567890'},
        'ungültig',
        42,
        {'id': 2, 'name': 'dm', 'number': '9001234567890'},
      ]);

      final cards = decodeJsonList<LoyaltyCard>(raw, LoyaltyCard.fromJson);
      expect(cards.length, 2);
      expect(cards.first.name, 'Payback');
      expect(cards.last.name, 'dm');
    });

    test('gibt leere Liste bei null, leerem String oder Nicht-Liste zurück', () {
      expect(decodeJsonList<LoyaltyCard>(null, LoyaltyCard.fromJson), isEmpty);
      expect(decodeJsonList<LoyaltyCard>('', LoyaltyCard.fromJson), isEmpty);
      expect(
        decodeJsonList<LoyaltyCard>('{"a":1}', LoyaltyCard.fromJson),
        isEmpty,
      );
      expect(
        decodeJsonList<LoyaltyCard>('not-json', LoyaltyCard.fromJson),
        isEmpty,
      );
    });
  });

  group('Models Roundtrip', () {
    test('LoyaltyCard toJson/fromJson bleibt stabil', () {
      final expires = DateTime(2027, 8, 15);
      final used = DateTime(2026, 12, 1, 10, 30);
      final card = LoyaltyCard(
        id: 7,
        name: 'EDEKA',
        number: '4001234567890',
        format: 'EAN13',
        colorHex: '#00529B',
        isFavorite: true,
        lastUsedAt: used,
        usageCount: 4,
        note: 'Kundennummer',
        expiresAt: expires,
        category: 'Supermarkt & Discounter',
        balance: '15,00 €',
        offerUrl: 'https://www.edeka.de/eh/angebote.jsp',
      );

      final decoded = LoyaltyCard.fromJson(card.toJson());
      expect(decoded.id, 7);
      expect(decoded.name, 'EDEKA');
      expect(decoded.number, '4001234567890');
      expect(decoded.format, 'EAN13');
      expect(decoded.isFavorite, isTrue);
      expect(decoded.usageCount, 4);
      expect(decoded.balance, '15,00 €');
      expect(decoded.offerUrl, 'https://www.edeka.de/eh/angebote.jsp');
      expect(decoded.expiresAt, expires);
      expect(decoded.lastUsedAt, used);
    });

    test('ShoppingItem und BrochureItem Roundtrip', () {
      final shop = ShoppingItem(
        id: 's1',
        title: 'Milch',
        quantity: 2,
        checked: false,
        storeName: 'Netto',
      );
      final shopDecoded = ShoppingItem.fromJson(shop.toJson());
      expect(shopDecoded.title, 'Milch');
      expect(shopDecoded.quantity, 2);
      expect(shopDecoded.storeName, 'Netto');

      const brochure = BrochureItem(
        'Eigener Markt',
        'Eigener Link',
        '#2F81F7',
        'https://example.com/deals',
        'Supermarkt & Discounter',
        isCustom: true,
      );
      final brochureDecoded = BrochureItem.fromJson(brochure.toJson());
      expect(brochureDecoded.name, 'Eigener Markt');
      expect(brochureDecoded.isCustom, isTrue);
    });
  });

  group('BackupValidator', () {
    test('parst gültiges JSON-Backup und Base64-Paket', () {
      final payload = jsonEncode({
        'schemaVersion': BackupValidator.supportedSchemaVersion,
        'app': 'KartenWallet',
        'cards': [
          {
            'id': 1,
            'name': 'EDEKA',
            'number': '4001234567890',
            'format': 'EAN13',
            'colorHex': '#00529B',
            'category': 'Supermarkt & Discounter',
            'offerUrl': 'javascript:alert(1)',
          },
        ],
      });

      final result = BackupValidator.parseCardsBackup(payload);
      expect(result.cards.length, 1);
      expect(result.cards.first.name, 'EDEKA');
      // Unsichere URL muss verworfen werden
      expect(result.cards.first.offerUrl, isEmpty);

      final encoded = base64Encode(utf8.encode(payload));
      final encodedResult = BackupValidator.parseCardsBackup(encoded);
      expect(encodedResult.cards.length, 1);
      expect(encodedResult.cards.first.name, 'EDEKA');
    });

    test('lehnt nicht unterstützte schemaVersion ab', () {
      final payload = jsonEncode({
        'schemaVersion': BackupValidator.supportedSchemaVersion + 99,
        'cards': [],
      });

      expect(
        () => BackupValidator.parseCardsBackup(payload),
        throwsFormatException,
      );
    });
  });
}