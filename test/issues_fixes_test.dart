import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:karten_wallet/data/backup_crypto.dart';
import 'package:karten_wallet/data/backup_validator.dart';
import 'package:karten_wallet/data/card_presets.dart';
import 'package:karten_wallet/data/provider_benefits_data.dart';
import 'package:karten_wallet/main.dart';
import 'package:karten_wallet/models/loyalty_card.dart';
import 'package:karten_wallet/models/receipt_entry.dart';
import 'package:karten_wallet/screens/card_detail_screen.dart';
import 'package:karten_wallet/screens/card_form_sheet.dart';
import 'package:karten_wallet/services/expiry_notification_service.dart';
import 'package:karten_wallet/widgets/barcode_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;

void main() {
  group('Issue #1 & #5: Base64-Data-URL & QR-Teilen Parser', () {
    test(
      'decodeBase64Safe dekodiert Data-URLs und ignoriert card_img:-Refs',
      () {
        final raw = base64Encode([1, 2, 3, 4]);
        expect(decodeBase64Safe(raw), Uint8List.fromList([1, 2, 3, 4]));
        expect(
          decodeBase64Safe('data:image/jpeg;base64,$raw'),
          Uint8List.fromList([1, 2, 3, 4]),
        );
        expect(decodeBase64Safe('card_img:front_1.jpg'), isNull);
      },
    );

    test('CardFormSheet.parseSharedCardQr erkennt KartenWallet-Teilen-QR', () {
      final payload = jsonEncode({
        'app': 'KartenWallet',
        'name': 'REWE',
        'number': '4001234567890',
        'format': 'EAN13',
        'category': 'Supermarkt & Discounter',
        'balance': '25,00 €',
      });

      final parsed = CardFormSheet.parseSharedCardQr(payload);
      expect(parsed, isNotNull);
      expect(parsed!['name'], 'REWE');
      expect(parsed['number'], '4001234567890');
      expect(parsed['format'], 'EAN13');
      expect(parsed['balance'], '25,00 €');

      expect(CardFormSheet.parseSharedCardQr('4001234567890'), isNull);
      expect(
        CardFormSheet.parseSharedCardQr('{"app":"Other","name":"X"}'),
        isNull,
      );
    });
  });

  group('Issue #2: Kassenbons bleiben beim Bearbeiten & Backup erhalten', () {
    testWidgets('CardFormSheet behält bestehende receipts beim Speichern bei', (
      WidgetTester tester,
    ) async {
      final existing = LoyaltyCard(
        id: 42,
        name: 'MediaMarkt',
        number: '12345678',
        format: 'CODE128',
        colorHex: '#DF0000',
        receipts: [
          ReceiptEntry(
            id: 'r1',
            title: 'Garantie-Bon',
            date: DateTime(2026, 12, 20),
            amount: '99,00 €',
            imageRef: 'card_img:receipt_1.jpg',
          ),
        ],
      );

      LoyaltyCard? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () async {
                  saved = await showModalBottomSheet<LoyaltyCard>(
                    context: ctx,
                    isScrollControlled: true,
                    builder: (_) =>
                        CardFormSheet(existing: existing, nextId: 43),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Änderungen speichern'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.receipts, hasLength(1));
      expect(saved!.receipts.first.title, 'Garantie-Bon');
      expect(saved!.receipts.first.imageRef, 'card_img:receipt_1.jpg');
    });

    test('BackupValidator behält receipts inkl. Data-URL-Bildern bei', () {
      final payload = jsonEncode({
        'schemaVersion': BackupValidator.supportedSchemaVersion,
        'cards': [
          {
            'id': 1,
            'name': 'Saturn',
            'number': '99887766',
            'format': 'CODE128',
            'receipts': [
              {
                'id': 'r9',
                'title': 'TV Bon',
                'date': '2026-12-20T10:00:00.000',
                'amount': '499,00 €',
                'imageRef': 'data:image/jpeg;base64,aGVsbG8=',
              },
            ],
          },
        ],
      });

      final parsed = BackupValidator.parseCardsBackup(payload);
      expect(parsed.cards.single.receipts, hasLength(1));
      expect(parsed.cards.single.receipts.first.title, 'TV Bon');
      expect(
        parsed.cards.single.receipts.first.imageRef,
        'data:image/jpeg;base64,aGVsbG8=',
      );
    });
  });

  group('Issue #3: Lokale Zeitzonen-Auflösung für Benachrichtigungen', () {
    test('resolveLocalTimeZoneName erkennt CET/CEST/MEZ als Europe/Berlin', () {
      tz.initializeTimeZones();
      expect(
        ExpiryNotificationService.resolveLocalTimeZoneName(
          timeZoneName: 'CET',
          timeZoneOffset: const Duration(hours: 1),
        ),
        'Europe/Berlin',
      );
      expect(
        ExpiryNotificationService.resolveLocalTimeZoneName(
          timeZoneName: 'W. Europe Standard Time',
          timeZoneOffset: const Duration(hours: 1),
        ),
        'Europe/Berlin',
      );
      expect(
        ExpiryNotificationService.resolveLocalTimeZoneName(
          timeZoneName: 'Europe/Berlin',
          timeZoneOffset: const Duration(hours: 1),
        ),
        'Europe/Berlin',
      );
    });
  });

  group(
    'Issue #4: CardDetailScreen Layout & mehrfaches Abziehen im Rechner',
    () {
      testWidgets(
        'Guthaben-Chip immer sichtbar & mehrfaches Abziehen rechnet korrekt',
        (WidgetTester tester) async {
          tester.view.physicalSize = const Size(360, 640);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          String? updatedBalance;
          final card = LoyaltyCard(
            id: 1,
            name: 'REWE',
            number: '4001234567890',
            format: 'EAN13',
            colorHex: '#CC071E',
            balance: '50,00 €',
          );

          await tester.pumpWidget(
            MaterialApp(
              home: CardDetailScreen(
                card: card,
                onToggleFavorite: () {},
                onBalanceChanged: (b) => updatedBalance = b,
                onEdit: () {},
                onDelete: () {},
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Kein Overflow auf 360x640 und Guthaben-Chip tippbar
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Guthaben: 50,00 €'));
          await tester.pumpAndSettle();

          // Erst 10 € abziehen -> 40,00 €
          final deltaField = find.widgetWithText(
            TextField,
            'Teilbetrag abziehen / aufladen',
          );
          await tester.enterText(deltaField, '10');
          await tester.tap(find.text('Abziehen'));
          await tester.pumpAndSettle();

          // Danach nochmal 5 € abziehen -> 35,00 € (nicht 45,00 €!)
          await tester.enterText(deltaField, '5');
          await tester.tap(find.text('Abziehen'));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Speichern'));
          await tester.pumpAndSettle();

          expect(updatedBalance, '35,00 €');
        },
      );

      testWidgets('Guthaben eintragen ist auch bei leerer Karte sichtbar', (
        WidgetTester tester,
      ) async {
        final freshCard = LoyaltyCard(
          id: 2,
          name: 'Lokaler Bäcker',
          number: '11223344',
          format: 'CODE128',
          colorHex: '#0050AA',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: CardDetailScreen(
              card: freshCard,
              onToggleFavorite: () {},
              onBalanceChanged: (_) {},
              onEdit: () {},
              onDelete: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Guthaben eintragen'), findsOneWidget);
      });
    },
  );

  group('Issue #6 & #8: Suchfeld bleibt erhalten & Online-Feed-Schalter', () {
    testWidgets(
      'Suchfeld behält Text über Tab-Wechsel & Settings zeigt Online-Schalter',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({
          'kartenwallet_onboarding_seen_v1': true,
          'kartenwallet_cards_v1': '[{"id":1,"name":"REWE","number":"4001234567890","format":"EAN13"}]',
        });
        await tester.pumpWidget(const KartenWalletApp());
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'REWE');
        await tester.pumpAndSettle();

        await tester.tap(find.text('Einstellungen'));
        await tester.pumpAndSettle();
        expect(find.text('Online-Angebote abrufen'), findsOneWidget);

        await tester.tap(find.text('Karten'));
        await tester.pumpAndSettle();

        final tf = tester.widget<TextField>(find.byType(TextField));
        expect(tf.controller?.text, 'REWE');
      },
    );
  });

  group('Issue #7: Präzises Marken-Matching ohne Fehlzuordnungen', () {
    test(
      'findBrandLogoAsset und findProviderBenefit vermeiden falsche Substrings',
      () {
        // Positiv-Beispiele
        expect(findBrandLogoAsset('dm'), 'assets/logos/dm.png');
        expect(findBrandLogoAsset('dm Drogerie'), 'assets/logos/dm.png');
        expect(findBrandLogoAsset('REWE Karte'), 'assets/logos/rewe.png');
        expect(findBrandLogoAsset('OBI Baumarkt'), 'assets/logos/obi.png');
        expect(findBrandLogoAsset('Lidl Plus'), 'assets/logos/lidl.png');
        expect(findProviderBenefit('dm Drogerie')?.displayName, 'dm');
        expect(findProviderBenefit('PaybackKarte')?.displayName, 'Payback');
        expect(findProviderBenefit('IKEA')?.displayName, 'IKEA Family');

        // Negativ-Beispiele (dürfen NICHT fälschlich dm, obi oder payback treffen)
        expect(findBrandLogoAsset('Landmarkt'), isNull);
        expect(findBrandLogoAsset('Stadtmuseum'), isNull);
        expect(findBrandLogoAsset('Mobilcom'), isNull);
        expect(findBrandLogoAsset('Autohaus Mobil'), isNull);
        expect(findProviderBenefit('Landmarkt'), isNull);
        expect(findProviderBenefit('Stadtmuseum'), isNull);
        expect(findProviderBenefit('Mobilcom'), isNull);
        expect(findProviderBenefit('Pay'), isNull);
      },
    );
  });

  group('Issue #10: Verschlüsseltes Backup (AES-256-GCM + PBKDF2)', () {
    test('encryptPayload & decryptPayload Roundtrip inkl. falschem Passwort', () async {
      const plain =
          '{"schemaVersion":1,"cards":[{"id":1,"name":"REWE","number":"1234"}]}';
      final encrypted = await BackupCrypto.encryptPayload(
        plain,
        'Geheim123!',
        iterations: 10000,
      );

      expect(BackupCrypto.isEncryptedBackup(encrypted), isTrue);
      expect(encrypted.contains('1234'), isFalse);

      final decrypted = await BackupCrypto.decryptPayload(
        encrypted,
        'Geheim123!',
      );
      expect(decrypted, plain);

      // Auch als Base64-Paket
      final b64Wrapped = base64Encode(utf8.encode(encrypted));
      expect(BackupCrypto.isEncryptedBackup(b64Wrapped), isTrue);
      expect(
        await BackupCrypto.decryptPayload(b64Wrapped, 'Geheim123!'),
        plain,
      );

      // Falsches Passwort muss FormatException werfen
      await expectLater(
        BackupCrypto.decryptPayload(encrypted, 'Falsch!'),
        throwsFormatException,
      );
    });
  });
}
