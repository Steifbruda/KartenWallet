import 'package:flutter_test/flutter_test.dart';
import 'package:karten_wallet/data/provider_benefits_data.dart';
import 'package:karten_wallet/models/loyalty_card.dart';
import 'package:karten_wallet/models/receipt_entry.dart';

void main() {
  test(
    'findProviderBenefit erkennt bekannte Anbieter inkl. Lidl Plus & REWE',
    () {
      final lidl = findProviderBenefit('Lidl Plus');
      expect(lidl, isNotNull);
      expect(lidl!.usesDynamicAppCode, isTrue);
      expect(lidl.androidPackage, isNotNull);

      final rewe = findProviderBenefit('REWE');
      expect(rewe, isNotNull);
      expect(rewe!.couponsUrl, isNotNull);

      final payback = findProviderBenefit('Payback');
      expect(payback, isNotNull);
      expect(payback!.checkoutTips, isNotEmpty);

      expect(findProviderBenefit('Shell ClubSmart'), isNotNull);
      expect(findProviderBenefit('OBI'), isNotNull);
      expect(findProviderBenefit('Fressnapf'), isNotNull);
      expect(findProviderBenefit('MediaMarkt'), isNotNull);
      expect(findProviderBenefit('Unbekannter Markt XYZ'), isNull);
    },
  );

  test('parseEuroAmount und formatEuroAmount arbeiten korrekt', () {
    expect(parseEuroAmount('25,00 €'), 25.0);
    expect(parseEuroAmount('12.5'), 12.5);
    expect(parseEuroAmount('1.234,56 €'), 1234.56);
    expect(parseEuroAmount(''), isNull);

    expect(formatEuroAmount(18.4), '18,40 €');
    expect(formatEuroAmount(-5), '0,00 €');
  });

  test('LoyaltyCard Roundtrip mit Kassenbon-Archiv (receipts)', () {
    final now = DateTime(2026, 12, 22);
    final card = LoyaltyCard(
      id: 1,
      name: 'MediaMarkt',
      number: '123456',
      format: 'CODE128',
      colorHex: '#DF0000',
      balance: '50,00 €',
      receipts: [
        ReceiptEntry(
          id: 'r1',
          title: 'Kopfhörer Garantie',
          date: now,
          amount: '79,99 €',
          imageRef: 'card_img:receipt_1.jpg',
        ),
      ],
    );

    final restored = LoyaltyCard.fromJson(card.toJson());
    expect(restored.receipts, hasLength(1));
    expect(restored.receipts.first.title, 'Kopfhörer Garantie');
    expect(restored.receipts.first.amount, '79,99 €');
    expect(restored.receipts.first.imageRef, 'card_img:receipt_1.jpg');
  });
}
