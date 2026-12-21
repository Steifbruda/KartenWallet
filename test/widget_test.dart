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
}