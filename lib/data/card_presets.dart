import 'brand_matcher.dart';

enum CardSortMode { smart, mostUsed, manual }

class CardPreset {
  final String colorHex;
  final String format;
  const CardPreset(this.colorHex, this.format);
}

const List<String> cardCategories = [
  'Supermarkt & Discounter',
  'Drogerie & Beauty',
  'Baumarkt & Garten',
  'Auto & Tanken',
  'Bonusprogramme',
  'Elektronik',
  'Mode & Sport',
  'Möbel & Wohnen',
  'Haustier',
  'Bücher & Medien',
  'Sonstiges',
];

const List<String> colorPalette = [
  '#0050AA',
  '#0046AA',
  '#D92B2B',
  '#0098A6',
  '#CC071E',
  '#E30613',
  '#0058A3',
  '#FF6600',
  '#006633',
  '#FFCC00',
  '#F58220',
  '#1A1A1A',
];

const Map<String, String> brandShort = {
  'ADAC': 'ADAC',
  'ALDI Nord': 'ALDI',
  'ALDI SÜD': 'ALDI',
  'Aral': 'ARAL',
  'BAUHAUS': 'BH',
  'C&A': 'C&A',
  'Deichmann': 'D',
  'DeutschlandCard': 'DC',
  'dm': 'dm',
  'Douglas': 'DGL',
  'EDEKA': 'E',
  'Esso': 'ESSO',
  'Fressnapf': 'FN',
  'Globus': 'GL',
  'H&M': 'H&M',
  'hagebaumarkt': 'hb',
  'Hornbach': 'HB',
  'IKEA Family': 'IKEA',
  'Intersport': 'IS',
  'Kaufland': 'K',
  'Lidl Plus': 'L+',
  'Marktkauf': 'MK',
  'MediaMarkt': 'MM',
  'Müller': 'M',
  'Netto': 'N',
  'Netto mit dem Scottie': 'NS',
  'New Yorker': 'NY',
  'NORMA': 'NO',
  'OBI': 'OBI',
  'Payback': 'PB',
  'PENNY': 'P',
  'POCO': 'PO',
  'REWE': 'REWE',
  'Roller': 'RO',
  'Rossmann': 'R',
  'Saturn': 'S',
  'Shell ClubSmart': 'SH',
  'Snipes': 'SN',
  'Thalia': 'T',
  'toom Baumarkt': 'toom',
};

const Map<String, String> brandLogos = {
  'ADAC': 'assets/logos/adac.png',
  'ALDI Nord': 'assets/logos/aldinord.png',
  'ALDI SÜD': 'assets/logos/aldisued.png',
  'Aral': 'assets/logos/aral.png',
  'BAUHAUS': 'assets/logos/bauhaus.png',
  'C&A': 'assets/logos/ca.png',
  'Deichmann': 'assets/logos/deichmann.png',
  'DeutschlandCard': 'assets/logos/deutschlandcard.png',
  'dm': 'assets/logos/dm.png',
  'Douglas': 'assets/logos/douglas.png',
  'EDEKA': 'assets/logos/edeka.png',
  'Esso': 'assets/logos/esso.png',
  'Fressnapf': 'assets/logos/fressnapf.png',
  'Globus': 'assets/logos/globus.png',
  'H&M': 'assets/logos/hm.png',
  'hagebaumarkt': 'assets/logos/hagebaumarkt.png',
  'Hornbach': 'assets/logos/hornbach.png',
  'IKEA Family': 'assets/logos/ikea.png',
  'Intersport': 'assets/logos/intersport.png',
  'Kaufland': 'assets/logos/kaufland.png',
  'Lidl Plus': 'assets/logos/lidl.png',
  'Lidl': 'assets/logos/lidl.png',
  'Marktkauf': 'assets/logos/marktkauf.png',
  'MediaMarkt': 'assets/logos/mediamarkt.png',
  'Müller': 'assets/logos/mueller.png',
  'Netto mit dem Scottie': 'assets/logos/netto.png',
  'Netto': 'assets/logos/nettorot.png',
  'New Yorker': 'assets/logos/newyorker.png',
  'NORMA': 'assets/logos/norma.png',
  'OBI': 'assets/logos/obi.png',
  'Payback': 'assets/logos/payback.png',
  'PENNY': 'assets/logos/penny.png',
  'POCO': 'assets/logos/poco.png',
  'REWE': 'assets/logos/rewe.png',
  'Roller': 'assets/logos/roller.png',
  'Rossmann': 'assets/logos/rossmann.png',
  'Saturn': 'assets/logos/saturn.png',
  'Shell ClubSmart': 'assets/logos/shell.png',
  'Snipes': 'assets/logos/snipes.png',
  'Thalia': 'assets/logos/thalia.png',
  'toom Baumarkt': 'assets/logos/toom.png',
};

const Map<String, CardPreset> cardPresets = {
  'ADAC': CardPreset('#FFCC00', 'AUTO'),
  'ALDI Nord': CardPreset('#004B93', 'AUTO'),
  'ALDI SÜD': CardPreset('#003B73', 'AUTO'),
  'Aral': CardPreset('#0066B2', 'AUTO'),
  'BAUHAUS': CardPreset('#E30613', 'AUTO'),
  'C&A': CardPreset('#005CA9', 'AUTO'),
  'Deichmann': CardPreset('#007A53', 'AUTO'),
  'DeutschlandCard': CardPreset('#005CA9', 'AUTO'),
  'dm': CardPreset('#0098A6', 'CODE128'),
  'Douglas': CardPreset('#00A99D', 'AUTO'),
  'EDEKA': CardPreset('#00529B', 'AUTO'),
  'Esso': CardPreset('#E30613', 'AUTO'),
  'Fressnapf': CardPreset('#007A33', 'AUTO'),
  'Globus': CardPreset('#F58220', 'AUTO'),
  'H&M': CardPreset('#CC071E', 'AUTO'),
  'hagebaumarkt': CardPreset('#006633', 'AUTO'),
  'Hornbach': CardPreset('#FF6600', 'AUTO'),
  'IKEA Family': CardPreset('#0058A3', 'CODE128'),
  'Intersport': CardPreset('#003399', 'AUTO'),
  'Kaufland': CardPreset('#E10915', 'CODE128'),
  'Lidl Plus': CardPreset('#0050AA', 'QR'),
  'Marktkauf': CardPreset('#00529B', 'AUTO'),
  'MediaMarkt': CardPreset('#DF0000', 'AUTO'),
  'Müller': CardPreset('#E85D04', 'AUTO'),
  'Netto': CardPreset('#D92B2B', 'CODE128'),
  'Netto mit dem Scottie': CardPreset('#000000', 'AUTO'),
  'New Yorker': CardPreset('#1A1A1A', 'AUTO'),
  'NORMA': CardPreset('#E30613', 'AUTO'),
  'OBI': CardPreset('#FF6600', 'EAN13'),
  'Payback': CardPreset('#0046AA', 'EAN13'),
  'PENNY': CardPreset('#CD1414', 'CODE128'),
  'POCO': CardPreset('#E30613', 'AUTO'),
  'REWE': CardPreset('#CC071E', 'EAN13'),
  'Roller': CardPreset('#004B93', 'AUTO'),
  'Rossmann': CardPreset('#E30613', 'CODE128'),
  'Saturn': CardPreset('#E85D04', 'AUTO'),
  'Shell ClubSmart': CardPreset('#DD1D21', 'AUTO'),
  'Snipes': CardPreset('#1A1A1A', 'AUTO'),
  'Thalia': CardPreset('#004B87', 'AUTO'),
  'toom Baumarkt': CardPreset('#E30613', 'AUTO'),
};

String? findBrandLogoAsset(String name) {
  return matchBrandEntry(name, brandLogos.entries);
}

CardPreset? findCardPreset(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return null;
  final direct = cardPresets[trimmed];
  if (direct != null) return direct;

  final lower = trimmed.toLowerCase();
  for (final entry in cardPresets.entries) {
    if (entry.key.toLowerCase() == lower) return entry.value;
  }
  return null;
}
