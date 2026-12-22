import 'package:flutter_test/flutter_test.dart';
import 'package:karten_wallet/services/offers_feed_service.dart';

void main() {
  test('OffersFeedService.parseFeed parst gültiges offers.json', () {
    const sample = '''
    {
      "schemaVersion": 1,
      "offers": [
        {
          "provider": "REWE",
          "title": "REWE Bonus Wochenangebote",
          "description": "Test",
          "url": "https://www.rewe.de/angebote/"
        },
        {
          "provider": "",
          "title": "Ohne Anbieter"
        }
      ]
    }
    ''';

    final offers = OffersFeedService.parseFeed(sample);
    expect(offers, hasLength(1));
    expect(offers.first.provider, 'REWE');
    expect(offers.first.title, 'REWE Bonus Wochenangebote');
    expect(offers.first.url, 'https://www.rewe.de/angebote/');
  });

  test('OffersFeedService.parseFeed gibt leere Liste bei ungültigem JSON', () {
    expect(OffersFeedService.parseFeed('not-json'), isEmpty);
    expect(OffersFeedService.parseFeed('{}'), isEmpty);
  });
}
