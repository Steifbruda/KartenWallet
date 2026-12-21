import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:karten_wallet/main.dart';

void main() {
  testWidgets('KartenWallet startet und zeigt den Titel', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const KartenWalletApp());
    await tester.pumpAndSettle();

    expect(find.text('KartenWallet'), findsOneWidget);
  });

  testWidgets('Navigation zwischen Karten, Einkauf und Prospekte funktioniert', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const KartenWalletApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Einkauf'));
    await tester.pumpAndSettle();
    expect(find.text('Einkaufsliste'), findsOneWidget);

    await tester.tap(find.text('Prospekte'));
    await tester.pumpAndSettle();
    expect(find.text('Prospekte'), findsNWidgets(2));

    await tester.tap(find.text('Karten'));
    await tester.pumpAndSettle();
    expect(find.text('KartenWallet'), findsOneWidget);
  });

  testWidgets('Einkaufsliste: Artikel hinzufügen, abhaken und erledigte entfernen', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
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
  });

  testWidgets('Sortiermodus wechselt zwischen Smart, Oft und Manuell', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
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
}