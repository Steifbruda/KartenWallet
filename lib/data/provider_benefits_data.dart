import 'brand_matcher.dart';

class ProviderBenefit {
  final String displayName;
  final String? couponsUrl;
  final String? androidPackage;
  final String? appStoreUrl;
  final bool usesDynamicAppCode;
  final List<String> checkoutTips;

  const ProviderBenefit({
    required this.displayName,
    this.couponsUrl,
    this.androidPackage,
    this.appStoreUrl,
    this.usesDynamicAppCode = false,
    this.checkoutTips = const [],
  });
}

const Map<String, ProviderBenefit> _providerBenefits = {
  'payback': ProviderBenefit(
    displayName: 'Payback',
    couponsUrl: 'https://www.payback.de/coupons',
    androidPackage: 'de.payback.client.android',
    usesDynamicAppCode: false,
    checkoutTips: [
      'Multi-Punkte / eCoupons vor dem Scannen aktivieren',
      'Kombinierbar mit Partnern wie dm, Aral, Penny & EDEKA',
    ],
  ),
  'rewe': ProviderBenefit(
    displayName: 'REWE',
    couponsUrl: 'https://www.rewe.de/aktionen/bonus-programm/',
    androidPackage: 'de.rewe.app.mobile',
    usesDynamicAppCode: true,
    checkoutTips: [
      'REWE Bonus-Coupons vor dem Bezahlen in der App aktivieren',
      'Pfandbon und Gutscheinkarte an der Kasse kombinieren',
    ],
  ),
  'lidl': ProviderBenefit(
    displayName: 'Lidl Plus',
    couponsUrl: 'https://www.lidl.de/c/lidl-plus/s10008384',
    androidPackage: 'com.lidl.eci.lidlplus',
    usesDynamicAppCode: true,
    checkoutTips: [
      'Alle benötigten Rabatt-Coupons vor dem Scannen aktivieren',
      'Nach dem Einkauf Rubbellos & digitalen Kassenbon prüfen',
    ],
  ),
  'lidlplus': ProviderBenefit(
    displayName: 'Lidl Plus',
    couponsUrl: 'https://www.lidl.de/c/lidl-plus/s10008384',
    androidPackage: 'com.lidl.eci.lidlplus',
    usesDynamicAppCode: true,
    checkoutTips: [
      'Alle benötigten Rabatt-Coupons vor dem Scannen aktivieren',
      'Nach dem Einkauf Rubbellos & digitalen Kassenbon prüfen',
    ],
  ),
  'dm': ProviderBenefit(
    displayName: 'dm',
    couponsUrl: 'https://www.dm.de/services/services-im-markt/glueckskind',
    androidPackage: 'de.dm.meindm.android',
    usesDynamicAppCode: false,
    checkoutTips: [
      'PAYBACK-Coupons & dm-App-Vorteile vor der Kasse prüfen',
      'eCoupons für Drogerie-Produkte kombinieren',
    ],
  ),
  'rossmann': ProviderBenefit(
    displayName: 'Rossmann',
    couponsUrl: 'https://www.rossmann.de/de/service-und-hilfe/rossmann-app',
    androidPackage: 'de.rossmann.app.android',
    usesDynamicAppCode: true,
    checkoutTips: [
      '10-%-Coupons & Produkt-Rabatte vor dem Bezahlen aktivieren',
      'Babywelt- oder Kundenkonto-Vorteile prüfen',
    ],
  ),
  'kaufland': ProviderBenefit(
    displayName: 'Kaufland Card',
    couponsUrl: 'https://filiale.kaufland.de/kaufland-card.html',
    androidPackage: 'de.kaufland.Kaufland',
    usesDynamicAppCode: true,
    checkoutTips: [
      'Treuepunkte & persönliche Coupons vor dem Scannen aktivieren',
      'Aktuelle Extra-Rabatte für Kaufland Card beachten',
    ],
  ),
  'edeka': ProviderBenefit(
    displayName: 'EDEKA',
    couponsUrl: 'https://www.edeka.de/services/edeka-app/',
    androidPackage: 'de.edeka.genussplus',
    usesDynamicAppCode: true,
    checkoutTips: [
      'Markt-Coupons & PAYBACK-Kombination vor der Kasse prüfen',
      'Wöchentliche Handzettel-Highlights checken',
    ],
  ),
  'penny': ProviderBenefit(
    displayName: 'PENNY',
    couponsUrl: 'https://www.penny.de/aktionen/penny-app',
    androidPackage: 'de.penny.app',
    usesDynamicAppCode: true,
    checkoutTips: [
      'App-Coupons & Treuepunkte vor dem Bezahlen aktivieren',
      'Ggf. mit PAYBACK-Punkteaktion kombinieren',
    ],
  ),
  'netto': ProviderBenefit(
    displayName: 'Netto',
    couponsUrl: 'https://www.netto-online.de/ueber-netto/Netto-App.chtm',
    androidPackage: 'de.netto_online.app',
    usesDynamicAppCode: true,
    checkoutTips: [
      'DeutschlandCard- / App-Coupons vor dem Scannen aktivieren',
      'Wochenend-Kracher & Mehrfach-Punkte prüfen',
    ],
  ),
  'nettomitdemscottie': ProviderBenefit(
    displayName: 'Netto mit dem Scottie',
    couponsUrl: 'https://www.netto.de/',
    usesDynamicAppCode: false,
    checkoutTips: [
      'Wöchentliche Angebote & Prospekt-Aktionen von Netto mit dem Scottie prüfen',
    ],
  ),
  'aldinord': ProviderBenefit(
    displayName: 'ALDI Nord',
    couponsUrl: 'https://www.aldi-nord.de/angebote.html',
    androidPackage: 'de.aldinord.app',
    usesDynamicAppCode: false,
    checkoutTips: ['Aktionsangebote der Woche vor dem Einkauf abgleichen'],
  ),
  'aldisued': ProviderBenefit(
    displayName: 'ALDI SÜD',
    couponsUrl: 'https://www.aldi-sued.de/de/angebote.html',
    androidPackage: 'de.aldisued.app',
    usesDynamicAppCode: false,
    checkoutTips: ['Aktionsangebote der Woche vor dem Einkauf abgleichen'],
  ),
  'deutschlandcard': ProviderBenefit(
    displayName: 'DeutschlandCard',
    couponsUrl: 'https://www.deutschlandcard.de/e-coupons',
    androidPackage: 'de.deutschlandcard.mobileapp',
    usesDynamicAppCode: false,
    checkoutTips: [
      'eCoupons vor dem Einkauf aktivieren',
      'Punkteaktionen bei teilnehmenden Partnern prüfen',
    ],
  ),
  'ikeafamily': ProviderBenefit(
    displayName: 'IKEA Family',
    couponsUrl: 'https://www.ikea.com/de/de/offers/family-offers/',
    androidPackage: 'com.ingka.ikea.app',
    usesDynamicAppCode: false,
    checkoutTips: [
      'IKEA Family Preise & Transportschutz werden beim Scannen aktiviert',
    ],
  ),
  'mueller': ProviderBenefit(
    displayName: 'Müller',
    couponsUrl: 'https://www.mueller.de/meine-vorteile/',
    androidPackage: 'de.mueller.app',
    usesDynamicAppCode: true,
    checkoutTips: ['Blüten-Rabatte & App-Coupons vor dem Bezahlen aktivieren'],
  ),
  'aral': ProviderBenefit(
    displayName: 'Aral',
    couponsUrl: 'https://www.aral.de/de/global/retail/payback.html',
    androidPackage: 'de.aral.app',
    usesDynamicAppCode: false,
    checkoutTips: ['PAYBACK Kraftstoff-Coupons vor dem Bezahlen aktivieren'],
  ),
  'shellclubsmart': ProviderBenefit(
    displayName: 'Shell ClubSmart',
    couponsUrl:
        'https://www.shell.de/punkten-und-sparen-mit-shell-clubsmart.html',
    androidPackage: 'com.shell.sitibv.motorist',
    usesDynamicAppCode: false,
    checkoutTips: [
      'Preisgarantie & ClubSmart-Punkteaktionen vor dem Tanken prüfen',
    ],
  ),
  'esso': ProviderBenefit(
    displayName: 'Esso',
    couponsUrl: 'https://www.esso.de/de-de/promotions',
    androidPackage: 'com.exxonmobil.esso',
    usesDynamicAppCode: false,
    checkoutTips: [
      'DeutschlandCard- oder Esso-Extras-Punkte an der Kasse vorzeigen',
    ],
  ),
  'globus': ProviderBenefit(
    displayName: 'Globus',
    couponsUrl: 'https://produkte.globus.de/angebote-der-woche/',
    androidPackage: 'de.globus.app',
    usesDynamicAppCode: true,
    checkoutTips: [
      'Tankgutschein-Rabatt & Mein Globus-Coupons vor dem Scannen aktivieren',
    ],
  ),
  'hornbach': ProviderBenefit(
    displayName: 'Hornbach',
    couponsUrl: 'https://www.hornbach.de/aktuelles/prospekte-und-kataloge/',
    androidPackage: 'de.hornbach.app',
    usesDynamicAppCode: false,
    checkoutTips: [
      'Dauertiefpreisgarantie & digitale Kassenbons im Kundenkonto prüfen',
    ],
  ),
  'obi': ProviderBenefit(
    displayName: 'OBI',
    couponsUrl: 'https://www.obi.de/heyobi/',
    androidPackage: 'de.obi.app',
    usesDynamicAppCode: true,
    checkoutTips: [
      'heyOBI-Sofortrabatte & Coupons vor dem Bezahlen aktivieren',
    ],
  ),
  'bauhaus': ProviderBenefit(
    displayName: 'BAUHAUS',
    couponsUrl: 'https://www.bauhaus.info/ad/angebote',
    androidPackage: 'de.bauhaus.app',
    usesDynamicAppCode: false,
    checkoutTips: [
      'PlusCard-Vorteile & Tiefpreisgarantie vor dem Einkauf checken',
    ],
  ),
  'hagebaumarkt': ProviderBenefit(
    displayName: 'hagebaumarkt',
    couponsUrl: 'https://www.hagebau.de/werbung/',
    androidPackage: 'de.hagebau.kundenkarte',
    usesDynamicAppCode: false,
    checkoutTips: [
      '3-%-Sofortrabatt mit Partner-Card an der Kasse nicht vergessen',
    ],
  ),
  'toombaumarkt': ProviderBenefit(
    displayName: 'toom Baumarkt',
    couponsUrl: 'https://toom.de/vorteilskarte/',
    androidPackage: 'de.toom.app',
    usesDynamicAppCode: false,
    checkoutTips: ['Vorteilskarten-Rabattstufe & aktuelle Aktionen prüfen'],
  ),
  'fressnapf': ProviderBenefit(
    displayName: 'Fressnapf',
    couponsUrl: 'https://www.fressnapf.de/friends/',
    androidPackage: 'com.fressnapf.app',
    usesDynamicAppCode: true,
    checkoutTips: ['Friends-Rabatte & App-Coupons vor dem Scannen aktivieren'],
  ),
  'thalia': ProviderBenefit(
    displayName: 'Thalia',
    couponsUrl: 'https://www.thalia.de/vorteile/cultclub',
    androidPackage: 'de.thalia.app',
    usesDynamicAppCode: false,
    checkoutTips: [
      'CultClub-Vorteile & PAYBACK-Kombination vor dem Bezahlen prüfen',
    ],
  ),
  'mediamarkt': ProviderBenefit(
    displayName: 'MediaMarkt',
    couponsUrl: 'https://www.mediamarkt.de/de/myaccount/loyalty',
    androidPackage: 'de.mediamarkt.app',
    usesDynamicAppCode: true,
    checkoutTips: [
      'myMediaMarkt-Punkte & Extra-Coupons vor dem Bezahlen aktivieren',
      'Kassenbon für Garantie direkt im Kassenbon-Archiv sichern',
    ],
  ),
  'saturn': ProviderBenefit(
    displayName: 'Saturn',
    couponsUrl: 'https://www.saturn.de/de/myaccount/loyalty',
    androidPackage: 'de.saturn.app',
    usesDynamicAppCode: true,
    checkoutTips: [
      'mySaturn-Punkte & Extra-Coupons vor dem Bezahlen aktivieren',
      'Kassenbon für Garantie direkt im Kassenbon-Archiv sichern',
    ],
  ),
  'douglas': ProviderBenefit(
    displayName: 'Douglas',
    couponsUrl: 'https://www.douglas.de/de/cp/beautycard/beautycard',
    androidPackage: 'de.douglas.app',
    usesDynamicAppCode: false,
    checkoutTips: ['Beauty Points & Gutscheine an der Kasse kombinieren'],
  ),
  'adac': ProviderBenefit(
    displayName: 'ADAC',
    couponsUrl: 'https://www.adac.de/mitgliedschaft/vorteilswelt/',
    androidPackage: 'de.adac.mobile',
    usesDynamicAppCode: false,
    checkoutTips: [
      'ADAC-Vorteilswelt-Rabatte bei Partnern (z. B. Tanken, Reisen) prüfen',
    ],
  ),
};

ProviderBenefit? findProviderBenefit(String cardName) {
  final entries = <MapEntry<String, ProviderBenefit>>[
    for (final e in _providerBenefits.entries) ...[
      MapEntry(e.value.displayName, e.value),
      MapEntry(e.key, e.value),
    ],
  ];
  return matchBrandEntry(cardName, entries);
}

/// Parst einen Betrag aus deutschem/internationalem Freitext, z. B. "25,00 €" -> 25.0.
double? parseEuroAmount(String raw) {
  final cleaned = raw
      .replaceAll('€', '')
      .replaceAll(RegExp(r'\b(eur|euro)\b', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+'), '')
      .trim();
  if (cleaned.isEmpty) return null;

  String normalized;
  if (cleaned.contains(',') && cleaned.contains('.')) {
    if (cleaned.lastIndexOf(',') > cleaned.lastIndexOf('.')) {
      normalized = cleaned.replaceAll('.', '').replaceAll(',', '.');
    } else {
      normalized = cleaned.replaceAll(',', '');
    }
  } else if (cleaned.contains(',')) {
    normalized = cleaned.replaceAll(',', '.');
  } else {
    normalized = cleaned;
  }

  final parsed = double.tryParse(normalized);
  if (parsed == null || !parsed.isFinite) return null;
  return parsed;
}

/// Prüft einheitlich, ob ein Gutschein/Guthaben noch aktiv ist (schließt 0,00 € aus).
bool hasActiveVoucherBalance(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return false;
  final parsed = parseEuroAmount(trimmed);
  if (parsed != null) return parsed > 0;
  return true;
}

String formatEuroAmount(double amount) {
  final safe = (!amount.isFinite || amount < 0) ? 0.0 : amount;
  return '${safe.toStringAsFixed(2).replaceAll('.', ',')} €';
}
