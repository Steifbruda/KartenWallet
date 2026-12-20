import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:karten_wallet/main.dart';

void main() {
  testWidgets('KartenWallet startet und zeigt den Titel', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const KartenWalletApp());
    await tester.pumpAndSettle();

    expect(find.text('KartenWallet'), findsOneWidget);
  });
}