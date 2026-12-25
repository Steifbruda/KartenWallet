import 'package:flutter_test/flutter_test.dart';
import 'package:karten_wallet/main.dart';
import 'package:karten_wallet/widgets/app_info_dialogs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('KartenWallet zeigt beim ersten Start den Hinweis-Dialog', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const KartenWalletApp());
    await tester.pumpAndSettle();

    expect(find.text('Willkommen bei KartenWallet'), findsOneWidget);
    await tester.tap(find.text('Verstanden'));
    await tester.pumpAndSettle();

    expect(find.text('Willkommen bei KartenWallet'), findsNothing);
    expect(find.text('KartenWallet'), findsOneWidget);
  });

  testWidgets('KartenWallet startet und zeigt den Titel', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'kartenwallet_onboarding_seen_v1': true,
    });
    await tester.pumpWidget(const KartenWalletApp());
    await tester.pumpAndSettle();

    expect(find.text('KartenWallet'), findsOneWidget);
  });

  testWidgets(
    'Navigation zwischen Karten, Einkauf und Prospekte funktioniert',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'kartenwallet_onboarding_seen_v1': true,
      });
      await tester.pumpWidget(const KartenWalletApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();
      expect(find.text('Einkaufsliste'), findsOneWidget);

      await tester.tap(find.text('Prospekte'));
      await tester.pumpAndSettle();
      expect(find.text('Prospekte & Gutscheine'), findsOneWidget);
      expect(find.text('Deine Gutscheine & Guthaben'), findsOneWidget);

      await tester.tap(find.text('Karten'));
      await tester.pumpAndSettle();
      expect(find.text('KartenWallet'), findsOneWidget);
    },
  );

  testWidgets(
    'Einkaufsliste: Artikel hinzufügen, abhaken und erledigte entfernen',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'kartenwallet_onboarding_seen_v1': true,
      });
      await tester.pumpWidget(const KartenWalletApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();

      expect(find.text('Einkaufsliste ist leer'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Hafermilch');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text('Hafermilch'), findsOneWidget);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();

      expect(find.text('1 erledigte entfernen'), findsOneWidget);

      await tester.tap(find.text('1 erledigte entfernen'));
      await tester.pumpAndSettle();

      expect(find.text('Einkaufsliste ist leer'), findsOneWidget);
    },
  );

  testWidgets('Sortiermodus wechselt zwischen Smart, Oft und Manuell', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'kartenwallet_onboarding_seen_v1': true,
    });
    await tester.pumpWidget(const KartenWalletApp());
    await tester.pumpAndSettle();

    expect(find.text('Smart'), findsOneWidget);

    await tester.tap(find.text('Smart'));
    await tester.pumpAndSettle();
    expect(find.text('Oft'), findsOneWidget);

    await tester.tap(find.text('Oft'));
    await tester.pumpAndSettle();
    expect(find.text('Manuell'), findsOneWidget);

    await tester.tap(find.text('Manuell'));
    await tester.pumpAndSettle();
    expect(find.text('Smart'), findsOneWidget);
  });

  testWidgets(
    'Einstellungen-Reiter zeigt Design, Backup, Info und Datenschutz',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'kartenwallet_onboarding_seen_v1': true,
      });
      await tester.pumpWidget(const KartenWalletApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Einstellungen'));
      await tester.pumpAndSettle();

      expect(find.text('Einstellungen'), findsNWidgets(2));
      expect(find.text('Design'), findsOneWidget);
      expect(find.text('Backup & Übertragung'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Feedback / Bug melden'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Über KartenWallet'), findsOneWidget);
      expect(find.textContaining(kAppVersionLabel), findsOneWidget);
      expect(find.text('Datenschutzerklärung'), findsOneWidget);
      expect(find.text('Feedback / Bug melden'), findsOneWidget);
    },
  );

  testWidgets(
    'Einkaufsliste sortiert erledigte Artikel automatisch nach unten',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'kartenwallet_onboarding_seen_v1': true,
      });
      await tester.pumpWidget(const KartenWalletApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Apfel');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Brot');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      // Brot liegt zuerst oben, Apfel darunter
      expect(
        tester.getTopLeft(find.text('Brot')).dy,
        lessThan(tester.getTopLeft(find.text('Apfel')).dy),
      );

      // Brot abhaken -> Apfel muss nach oben rutschen
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('Apfel')).dy,
        lessThan(tester.getTopLeft(find.text('Brot')).dy),
      );
    },
  );

  testWidgets('Startet ohne vorgefertigte Demo-Karten', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'kartenwallet_onboarding_seen_v1': true,
    });
    await tester.pumpWidget(const KartenWalletApp());
    await tester.pumpAndSettle();

    expect(find.text('Noch keine Karten vorhanden'), findsOneWidget);
    expect(find.text('Payback'), findsNothing);
    expect(find.text('Netto'), findsNothing);
    expect(find.text('dm'), findsNothing);
  });

  testWidgets('Kartensuche filtert die angezeigten Karten', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'kartenwallet_onboarding_seen_v1': true,
      'kartenwallet_cards_v1': '[{"id":1,"name":"Payback","number":"2401234567890","format":"EAN13"}]',
    });
    await tester.pumpWidget(const KartenWalletApp());
    await tester.pumpAndSettle();

    expect(find.text('Payback'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nichtvorhandenxyz');
    await tester.pumpAndSettle();

    expect(find.text('Keine Karten gefunden'), findsOneWidget);
  });
}
