import 'package:flutter_test/flutter_test.dart';
import 'package:karten_wallet/data/provider_benefits_data.dart';

void main() {
  test('findProviderBenefit erkennt bekannte Anbieter inkl. Lidl Plus & REWE', () {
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

    expect(findProviderBenefit('Unbekannter Markt XYZ'), isNull);
  });

  test('parseEuroAmount und formatEuroAmount arbeiten korrekt', () {
    expect(parseEuroAmount('25,00 €'), 25.0);
    expect(parseEuroAmount('12.5'), 12.5);
    expect(parseEuroAmount('1.234,56 €'), 1234.56);
    expect(parseEuroAmount(''), isNull);

    expect(formatEuroAmount(18.4), '18,40 €');
    expect(formatEuroAmount(-5), '0,00 €');
  });
}
