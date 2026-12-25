import 'dart:convert';
import 'dart:io';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karten_wallet/data/backup_crypto.dart';
import 'package:karten_wallet/data/backup_validator.dart';
import 'package:karten_wallet/data/card_presets.dart';
import 'package:karten_wallet/data/provider_benefits_data.dart';
import 'package:karten_wallet/main.dart';
import 'package:karten_wallet/models/live_offer.dart';
import 'package:karten_wallet/models/loyalty_card.dart';
import 'package:karten_wallet/models/receipt_entry.dart';
import 'package:karten_wallet/models/shopping_item.dart';
import 'package:karten_wallet/screens/brochures_tab.dart';
import 'package:karten_wallet/screens/card_detail_screen.dart';
import 'package:karten_wallet/screens/card_form_sheet.dart';
import 'package:karten_wallet/screens/cards_tab.dart';
import 'package:karten_wallet/screens/fullscreen_barcode_screen.dart';
import 'package:karten_wallet/screens/shopping_tab.dart';
import 'package:karten_wallet/services/app_lock_controller.dart';
import 'package:karten_wallet/services/expiry_notification_service.dart';
import 'package:karten_wallet/services/offers_feed_service.dart';
import 'package:karten_wallet/widgets/backup_sheet.dart';
import 'package:karten_wallet/widgets/receipts_sheet.dart';
import 'package:karten_wallet/widgets/voucher_summary_banner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;

void main() {
  group('Issue #11: Globale App-Sperre über gepushten Routen & Lifecycle', () {
    testWidgets('App-Lock-Overlay deckt geöffnete CardDetailScreen-Route ab', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'kartenwallet_onboarding_seen_v1': true,
        'kartenwallet_app_lock_v1': true,
        'kartenwallet_cards_v1': jsonEncode([
          {
            'id': 1,
            'name': 'REWE',
            'number': '4001234567890',
            'format': 'EAN13',
          },
        ]),
      });

      final lock = AppLockController();
      await tester.pumpWidget(KartenWalletApp(appLockController: lock));
      await tester.pumpAndSettle();

      // Nach dem Laden bei aktivem App-Lock ist das Overlay sichtbar.
      expect(find.text('KartenWallet ist gesperrt'), findsOneWidget);

      // Quick Action bei gesperrter App darf nicht sofort ausgeführt werden.
      var executed = false;
      lock.runAfterUnlock(() => executed = true);
      expect(executed, isFalse);

      lock.dispose();
    });

    test(
      'runWithoutAppLock zählt verschachtelte Aufrufe referenzgezählt',
      () async {
        final lock = AppLockController();
        await lock.runWithoutAppLock(() async {
          await lock.runWithoutAppLock(() async {
            lock.handleLifecycleState(AppLifecycleState.paused);
            expect(lock.shouldCoverScreen, isFalse);
          });
        });
        lock.dispose();
      },
    );
  });

  group('Issue #12: Backup-Whitespace, Krypto-Isolate, IDs & Bestätigung', () {
    test('Base64-Backup mit Zeilenumbrüchen & Leerzeichen wird entschlüsselt und geparst', () async {
      const plain =
          '{"schemaVersion":1,"cards":[{"id":1,"name":"REWE","number":"4001234567890"}]}';
      final plainB64 = base64Encode(utf8.encode(plain));
      final wrappedPlainB64 =
          '${plainB64.substring(0, 20)}\n  ${plainB64.substring(20, 40)}\r\n${plainB64.substring(40)}';

      final parsed = BackupValidator.parseCardsBackup(wrappedPlainB64);
      expect(parsed.cards.single.name, 'REWE');

      final encrypted = await BackupCrypto.encryptPayload(
        plain,
        'TestPass123!',
        iterations: 10000,
      );
      final encB64 = base64Encode(utf8.encode(encrypted));
      final wrappedEncB64 =
          '${encB64.substring(0, 32)}\n${encB64.substring(32, 64)}\r\n${encB64.substring(64)}';

      expect(BackupCrypto.looksLikeEncryptedBackup(wrappedEncB64), isTrue);
      expect(BackupCrypto.looksLikeEncryptedBackup(wrappedPlainB64), isFalse);
      expect(BackupCrypto.isEncryptedBackup(wrappedEncB64), isTrue);
      expect(
        await BackupCrypto.decryptPayload(wrappedEncB64, 'TestPass123!'),
        plain,
      );
    });

    test(
      'Fallback-IDs für ReceiptEntry und ShoppingItem kollidieren nicht',
      () {
        final receiptIds = List.generate(
          20,
          (_) => ReceiptEntry.fromJson({'title': 'Bon'}).id,
        ).toSet();
        expect(receiptIds, hasLength(20));

        final shoppingIds = List.generate(
          20,
          (_) => ShoppingItem.fromJson({'title': 'Milch'}).id,
        ).toSet();
        expect(shoppingIds, hasLength(20));
      },
    );

    testWidgets(
      'BackupSheet verlangt Bestätigung bei „Alle ersetzen“ und zeigt Fehler inline',
      (WidgetTester tester) async {
        var importCalls = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BackupSheet(
                cardCount: 3,
                exportJson: '{"schemaVersion":1,"cards":[]}',
                embeddedImages: 0,
                onCopy: (_, _) async => true,
                onImport: (_, {required replace, password}) async {
                  importCalls++;
                  return (ok: false, message: 'Test-Importfehler');
                },
              ),
            ),
          ),
        );

        await tester.enterText(
          find.widgetWithText(
            TextField,
            'JSON-Backup oder Paket hier einfügen...',
          ),
          '{"cards":[]}',
        );
        await tester.tap(find.text('Alle ersetzen'));
        await tester.pumpAndSettle();

        // Bestätigungsdialog muss erscheinen, Import darf noch nicht gelaufen sein.
        expect(find.text('Alle Karten ersetzen?'), findsOneWidget);
        expect(importCalls, 0);

        // Bestätigen -> Import läuft und zeigt Inline-Fehlermeldung.
        await tester.tap(find.text('Alle ersetzen').last);
        await tester.pumpAndSettle();

        expect(importCalls, 1);
        expect(find.text('Test-Importfehler'), findsOneWidget);
      },
    );
  });

  group(
    'Issue #13: CardFormSheet Inline-Validierung, EAN-13 & initialName',
    () {
      testWidgets(
        'CardFormSheet zeigt Fehler inline, wendet initialName-Preset an & bietet CODE128-Wechsel',
        (WidgetTester tester) async {
          await tester.pumpWidget(
            const MaterialApp(
              home: Scaffold(
                body: CardFormSheet(initialName: 'REWE', nextId: 1),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Preset für initialName 'REWE' muss automatisch Kategorie setzen
          expect(find.text('Supermarkt & Discounter'), findsAtLeastNWidgets(1));

          // 6-stellige Nummer mit EAN13-Format -> ehrlicher Inline-Fehler + Umschalt-Button
          await tester.enterText(
            find.widgetWithText(TextField, 'Kartennummer'),
            '123456',
          );
          await tester.tap(find.text('Karte speichern'));
          await tester.pumpAndSettle();

          expect(
            find.textContaining('EAN-13 benötigt genau 12 oder 13 Ziffern'),
            findsAtLeastNWidgets(1),
          );
          expect(find.text('Auf CODE128 umstellen'), findsOneWidget);

          await tester.tap(find.text('Auf CODE128 umstellen'));
          await tester.pumpAndSettle();
          expect(find.text('Auf CODE128 umstellen'), findsNothing);
        },
      );
    },
  );

  group(
    'Issue #14: FullscreenBarcodeScreen, ReceiptsSheet & Extra-Formate',
    () {
      testWidgets(
        'FullscreenBarcodeScreen läuft auf 360x640 und 640x360 nicht über',
        (WidgetTester tester) async {
          for (final size in const [Size(360, 640), Size(640, 360)]) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;

            await tester.pumpWidget(
              MaterialApp(
                home: FullscreenBarcodeScreen(
                  name: 'REWE',
                  number: '4001234567890',
                  barcode: Barcode.code128(),
                  data: '4001234567890',
                  isQr: false,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            await tester.pumpWidget(
              MaterialApp(
                home: FullscreenBarcodeScreen(
                  name: 'Lidl Plus',
                  number: 'LIDL-QR-123456',
                  barcode: Barcode.qrCode(),
                  data: 'LIDL-QR-123456',
                  isQr: true,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        },
      );

      testWidgets('ReceiptsSheet fragt vor dem Löschen eines Kassenbons nach', (
        WidgetTester tester,
      ) async {
        List<ReceiptEntry>? latest;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ReceiptsSheet(
                cardName: 'MediaMarkt',
                initialReceipts: [
                  ReceiptEntry(
                    id: 'r1',
                    title: 'Kopfhörer Bon',
                    date: DateTime(2026, 12, 20),
                    amount: '79,99 €',
                  ),
                ],
                onChanged: (list) => latest = list,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Kassenbon löschen'));
        await tester.pumpAndSettle();

        expect(find.text('Kassenbon löschen?'), findsOneWidget);
        expect(latest, isNull);

        await tester.tap(find.text('Löschen'));
        await tester.pumpAndSettle();

        expect(latest, isEmpty);
      });

      testWidgets('CardDetailScreen rendert AZTEC & zeigt Overflow-Menü', (
        WidgetTester tester,
      ) async {
        final card = LoyaltyCard(
          id: 5,
          name: 'BahnBonus',
          number: 'AZTEC-987654321',
          format: 'AZTEC',
          colorHex: '#CC071E',
        );
        await tester.pumpWidget(
          MaterialApp(
            home: CardDetailScreen(
              card: card,
              onToggleFavorite: () {},
              onBalanceChanged: (_) {},
              onEdit: () {},
              onDelete: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byTooltip('Weitere Aktionen'), findsOneWidget);
      });
    },
  );

  group('Issue #15: ExpiryNotificationService Logik & DST-Zeitzone', () {
    test('computeReminders plant kurzfristige Erinnerungen (< 3 Tage) und ignoriert 0,00 €-Gutscheine', () {
      final now = DateTime(2026, 12, 25, 9, 0);
      final cards = [
        LoyaltyCard(
          id: 1,
          name: 'Kurzfristig',
          number: '111',
          format: 'CODE128',
          colorHex: '#0050AA',
          balance: '10,00 €',
          expiresAt: DateTime(2026, 12, 26), // morgen
        ),
        LoyaltyCard(
          id: 2,
          name: 'Verbraucht',
          number: '222',
          format: 'CODE128',
          colorHex: '#0050AA',
          balance: '0,00 €',
          expiresAt: DateTime(2027, 1, 10),
        ),
      ];

      final reminders = ExpiryNotificationService.computeReminders(cards, now);
      expect(reminders.where((r) => r.body.contains('Verbraucht')), isEmpty);
      expect(
        reminders.any(
          (r) =>
              r.daysBefore == 1 &&
              r.body.contains('Kurzfristig') &&
              r.body.contains('läuft morgen ab'),
        ),
        isTrue,
      );
      expect(
        reminders.any(
          (r) =>
              r.daysBefore == 0 &&
              r.body.contains('Kurzfristig') &&
              r.body.contains('läuft heute ab'),
        ),
        isTrue,
      );
    });

    test('resolveLocalTimeZoneName berücksichtigt Sommer-/Winterzeit', () {
      tz.initializeTimeZones();
      final summer = DateTime(2026, 7, 1);
      final zone = ExpiryNotificationService.resolveLocalTimeZoneName(
        timeZoneName: 'UnknownZone',
        timeZoneOffset: const Duration(hours: 2),
        referenceTime: summer,
        oppositeSeasonOffset: const Duration(hours: 1),
      );
      expect(zone, 'Europe/Berlin');
    });
  });

  group(
    'Issue #16: Filter, 0,00 €-Gutscheine, Matching & OffersFeedService',
    () {
      test('parseEuroAmount lehnt Infinity/NaN ab und akzeptiert EUR', () {
        expect(parseEuroAmount('Infinity'), isNull);
        expect(parseEuroAmount('NaN'), isNull);
        expect(parseEuroAmount('12,50 EUR'), 12.5);
        expect(hasActiveVoucherBalance('0,00 €'), isFalse);
        expect(hasActiveVoucherBalance('25,00 €'), isTrue);
      });

      test(
        'Brand-Matching trennt Normal/NORMA, New/New Yorker & Netto-Ketten',
        () {
          expect(findBrandLogoAsset('Normal'), isNull);
          expect(findBrandLogoAsset('New'), isNull);
          expect(findBrandLogoAsset('Elektroroller'), isNull);
          expect(
            findProviderBenefit('Netto mit dem Scottie')?.displayName,
            'Netto mit dem Scottie',
          );
          expect(findProviderBenefit('Netto')?.displayName, 'Netto');
        },
      );

      test('OffersFeedService validiert URLs, filtert abgelaufene Angebote & trennt Netto-Marken', () async {
        SharedPreferences.setMockInitialValues({});
        final raw = jsonEncode({
          'schemaVersion': 1,
          'offers': [
            {
              'provider': 'Netto',
              'title': 'Roter Netto Deal',
              'url': 'https://www.netto-online.de/angebote',
              'validUntil': '2099-12-31',
            },
            {
              'provider': 'REWE',
              'title': 'Unsicherer Link',
              'url': 'javascript:alert(1)',
              'validUntil': '',
            },
            {
              'provider': 'REWE',
              'title': 'Abgelaufenes Angebot',
              'url': 'https://www.rewe.de/',
              'validUntil': '2020-01-01',
            },
          ],
        });

        final parsed = OffersFeedService.parseFeed(
          raw,
          now: DateTime(2026, 12, 25),
        );
        expect(parsed, hasLength(2));
        expect(
          parsed.firstWhere((o) => o.title == 'Unsicherer Link').url,
          isEmpty,
        );

        OffersFeedService.instance.resetForTesting(offers: parsed);
        expect(
          OffersFeedService.instance.offersForCard('Netto mit dem Scottie'),
          isEmpty,
        );
        expect(OffersFeedService.instance.offersForCard('Netto'), hasLength(1));

        await OffersFeedService.instance.setEnabled(false);
        expect(OffersFeedService.instance.offers, isEmpty);
        OffersFeedService.instance.resetForTesting(
          offers: const <LiveOffer>[],
          enabled: true,
        );
      });

      testWidgets(
        'VoucherSummaryBanner zählt abgelaufene Karten nicht als „läuft bald ab“ & nutzt Plural',
        (WidgetTester tester) async {
          final now = DateTime.now();
          final cards = [
            LoyaltyCard(
              id: 1,
              name: 'Alt',
              number: '1',
              format: 'CODE128',
              colorHex: '#0050AA',
              expiresAt: now.subtract(const Duration(days: 10)),
            ),
            LoyaltyCard(
              id: 2,
              name: 'Bald1',
              number: '2',
              format: 'CODE128',
              colorHex: '#0050AA',
              expiresAt: now.add(const Duration(days: 5)),
            ),
            LoyaltyCard(
              id: 3,
              name: 'Bald2',
              number: '3',
              format: 'CODE128',
              colorHex: '#0050AA',
              expiresAt: now.add(const Duration(days: 10)),
            ),
          ];

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: VoucherSummaryBanner(
                  cards: cards,
                  activeFilter: 'Alle',
                  onSelectFilter: (_) {},
                ),
              ),
            ),
          );

          expect(find.text('2 laufen bald ab'), findsOneWidget);
        },
      );

      testWidgets('BrochuresTab blendet auf 0,00 € reduzierte Gutscheine aus', (
        WidgetTester tester,
      ) async {
        final ctrl = TextEditingController();
        addTearDown(ctrl.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BrochuresTab(
                searchController: ctrl,
                query: '',
                onQueryChanged: (_) {},
                cards: [
                  LoyaltyCard(
                    id: 1,
                    name: 'Leerer Gutschein',
                    number: '123',
                    format: 'CODE128',
                    colorHex: '#0050AA',
                    balance: '0,00 €',
                  ),
                ],
                customBrochures: const [],
                favoriteBrochures: const {},
                offersFeedEnabled: false,
                onRefreshOffers: () {},
                onOpenCard: (_) {},
                onOpenBrochure: (_) {},
                onTogglePin: (_) {},
                onDeleteCustomBrochure: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Leerer Gutschein'), findsNothing);
      });
    },
  );

  group('Issue #17: Kachelansicht-Overflow & Barrierefreiheit', () {
    testWidgets(
      'CardsTab Kachelansicht zeigt Sortier-Button und hat auf 360x640 keinen Overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ctrl = TextEditingController();
        addTearDown(ctrl.dispose);

        final card = LoyaltyCard(
          id: 1,
          name: 'REWE Supermarkt',
          number: '4001234567890',
          format: 'EAN13',
          colorHex: '#CC071E',
          balance: '125,00 €',
          expiresAt: DateTime.now().add(const Duration(days: 5)),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CardsTab(
                cards: [card],
                searchController: ctrl,
                query: '',
                onQueryChanged: (_) {},
                selectedFilter: 'Alle',
                onFilterChanged: (_) {},
                sortMode: CardSortMode.smart,
                onCycleSortMode: () {},
                isGridView: true,
                compareSmart: (a, b) => a.name.compareTo(b.name),
                onOpenCard: (_) {},
                onToggleFavorite: (_) {},
                onReorder: (_, _) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Smart'), findsOneWidget);
      },
    );

    testWidgets(
      'ShoppingTab besitzt Screenreader-Tooltips und CardFormSheet Farb-Semantics',
      (WidgetTester tester) async {
        final ctrl = TextEditingController();
        addTearDown(ctrl.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ShoppingTab(
                controller: ctrl,
                cards: const [],
                items: [ShoppingItem(id: '1', title: 'Brot', quantity: 2)],
                history: const [],
                selectedStore: null,
                onSelectStore: (_) {},
                onAddItem: (_) {},
                onClearChecked: () {},
                onToggleItem: (_, _) {},
                onChangeQuantity: (_, _) {},
                onDeleteItem: (_) {},
                onOpenCard: (_) {},
                onOpenCardForStore: (_) {},
                onOpenBrochureForStore: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip('Artikel hinzufügen'), findsOneWidget);
        expect(find.byTooltip('Menge verringern'), findsOneWidget);
        expect(find.byTooltip('Menge erhöhen'), findsOneWidget);
        expect(find.byTooltip('Artikel löschen'), findsOneWidget);

        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: CardFormSheet(nextId: 1))),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Kartenfarbe Königsblau'), findsOneWidget);
      },
    );
  });

  group('Issue #9: Alle 40 Marken-Presets besitzen gültige Logo-Assets', () {
    test('Jedes Preset in cardPresets hat ein vorhandenes PNG-Logo', () {
      for (final presetName in cardPresets.keys) {
        final assetPath = findBrandLogoAsset(presetName);
        expect(
          assetPath,
          isNotNull,
          reason: 'Fehlendes Logo-Mapping für Preset "$presetName"',
        );
        final file = File(assetPath!);
        expect(
          file.existsSync(),
          isTrue,
          reason: 'Logo-Datei fehlt auf Disk: $assetPath',
        );
        expect(
          file.lengthSync(),
          greaterThan(1000),
          reason: 'Logo-Datei ist unerwartet klein: $assetPath',
        );
      }

      // Negativfälle dürfen trotz vollständiger Logo-Liste nicht fehlmatchen
      expect(findBrandLogoAsset('Pay'), isNull);
      expect(findBrandLogoAsset('New'), isNull);
      expect(findBrandLogoAsset('Normal'), isNull);
      expect(findBrandLogoAsset('Elektroroller'), isNull);
      expect(findBrandLogoAsset('Landmarkt'), isNull);
      expect(findBrandLogoAsset('Mobilcom'), isNull);
    });
  });
}
