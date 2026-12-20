import 'dart:async';
import 'dart:convert';
import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart' hide Barcode;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:home_widget/home_widget.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mobile_scanner/mobile_scanner.dart' as ms;
import 'package:quick_actions/quick_actions.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

void main() {
  runApp(const KartenWalletApp());
}

// Feste Akzentfarben
const Color accentBlue = Color(0xFF2F81F7);
const Color dangerRed = Color(0xFFDA3633);
const Color favoriteGold = Color(0xFFE3B341);
const Color warningOrange = Color(0xFFF0883E);
const Color successGreen = Color(0xFF2EA043);

// Dynamische Farbpalette für Dark Mode & Light Mode
class AppColors {
  final Color bgMain;
  final Color bgSurface;
  final Color bgElevated;
  final Color borderSubtle;
  final Color textPrimary;
  final Color textMuted;
  final Color highlightBlue;

  const AppColors({
    required this.bgMain,
    required this.bgSurface,
    required this.bgElevated,
    required this.borderSubtle,
    required this.textPrimary,
    required this.textMuted,
    required this.highlightBlue,
  });

  static const AppColors dark = AppColors(
    bgMain: Color(0xFF0D1117),
    bgSurface: Color(0xFF161B22),
    bgElevated: Color(0xFF1C2128),
    borderSubtle: Color(0xFF30363D),
    textPrimary: Color(0xFFF0F6FC),
    textMuted: Color(0xFF8B949E),
    highlightBlue: Color(0xFF58A6FF),
  );

  static const AppColors light = AppColors(
    bgMain: Color(0xFFF4F6F9),
    bgSurface: Color(0xFFFFFFFF),
    bgElevated: Color(0xFFFFFFFF),
    borderSubtle: Color(0xFFD0D7DE),
    textPrimary: Color(0xFF1F2328),
    textMuted: Color(0xFF57606A),
    highlightBlue: Color(0xFF0969DA),
  );

  static AppColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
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

enum CardSortMode { smart, mostUsed, manual }

class LoyaltyCard {
  final int id;
  final String name;
  final String number;
  final String format; // EAN13, CODE128, QR, IMAGE
  final String colorHex;
  final String imageBase64;
  final String backImageBase64;
  final bool isFavorite;
  final DateTime? lastUsedAt;
  final int usageCount;
  final String note;
  final DateTime? expiresAt;
  final String category;
  final String balance;

  LoyaltyCard({
    required this.id,
    required this.name,
    required this.number,
    required this.format,
    required this.colorHex,
    this.imageBase64 = '',
    this.backImageBase64 = '',
    this.isFavorite = false,
    this.lastUsedAt,
    this.usageCount = 0,
    this.note = '',
    this.expiresAt,
    this.category = 'Sonstiges',
    this.balance = '',
  });

  bool get hasImage => imageBase64.isNotEmpty || backImageBase64.isNotEmpty;
  bool get hasFrontImage => imageBase64.isNotEmpty;
  bool get hasBackImage => backImageBase64.isNotEmpty;

  LoyaltyCard copyWith({
    int? id,
    String? name,
    String? number,
    String? format,
    String? colorHex,
    String? imageBase64,
    String? backImageBase64,
    bool? isFavorite,
    DateTime? lastUsedAt,
    int? usageCount,
    String? note,
    DateTime? expiresAt,
    bool clearExpiresAt = false,
    String? category,
    String? balance,
  }) {
    return LoyaltyCard(
      id: id ?? this.id,
      name: name ?? this.name,
      number: number ?? this.number,
      format: format ?? this.format,
      colorHex: colorHex ?? this.colorHex,
      imageBase64: imageBase64 ?? this.imageBase64,
      backImageBase64: backImageBase64 ?? this.backImageBase64,
      isFavorite: isFavorite ?? this.isFavorite,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      usageCount: usageCount ?? this.usageCount,
      note: note ?? this.note,
      expiresAt: clearExpiresAt ? null : (expiresAt ?? this.expiresAt),
      category: category ?? this.category,
      balance: balance ?? this.balance,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'number': number,
        'format': format,
        'color': colorHex,
        'imageBase64': imageBase64,
        'backImageBase64': backImageBase64,
        'isFavorite': isFavorite,
        'lastUsedAt': lastUsedAt?.toIso8601String(),
        'usageCount': usageCount,
        'note': note,
        'expiresAt': expiresAt?.toIso8601String(),
        'category': category,
        'balance': balance,
      };

  factory LoyaltyCard.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] as String?) ?? 'Karte';
    final rawCat = json['category'] as String?;
    return LoyaltyCard(
      id: (json['id'] as int?) ?? 0,
      name: name,
      number: (json['number'] as String?) ?? '',
      format: (json['format'] as String?) ?? 'CODE128',
      colorHex: (json['color'] as String?) ?? '#0050AA',
      imageBase64: (json['imageBase64'] as String?) ?? '',
      backImageBase64: (json['backImageBase64'] as String?) ?? '',
      isFavorite: (json['isFavorite'] as bool?) ?? false,
      lastUsedAt: json['lastUsedAt'] is String
          ? DateTime.tryParse(json['lastUsedAt'] as String)
          : null,
      usageCount: (json['usageCount'] as int?) ?? 0,
      note: (json['note'] as String?) ?? '',
      expiresAt: json['expiresAt'] is String
          ? DateTime.tryParse(json['expiresAt'] as String)
          : null,
      category: (rawCat != null && rawCat.isNotEmpty) ? rawCat : inferCategoryForName(name),
      balance: (json['balance'] as String?) ?? '',
    );
  }
}

class ShoppingItem {
  final String id;
  final String title;
  final int quantity;
  final String storeName;
  final bool checked;

  ShoppingItem({
    required this.id,
    required this.title,
    this.quantity = 1,
    this.storeName = '',
    this.checked = false,
  });

  ShoppingItem copyWith({
    String? id,
    String? title,
    int? quantity,
    String? storeName,
    bool? checked,
  }) =>
      ShoppingItem(
        id: id ?? this.id,
        title: title ?? this.title,
        quantity: quantity ?? this.quantity,
        storeName: storeName ?? this.storeName,
        checked: checked ?? this.checked,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'quantity': quantity,
        'storeName': storeName,
        'checked': checked,
      };

  factory ShoppingItem.fromJson(Map<String, dynamic> json) => ShoppingItem(
        id: (json['id'] as String?) ?? DateTime.now().microsecondsSinceEpoch.toString(),
        title: (json['title'] as String?) ?? '',
        quantity: ((json['quantity'] as int?) ?? 1).clamp(1, 999),
        storeName: (json['storeName'] as String?) ?? '',
        checked: (json['checked'] as bool?) ?? false,
      );
}

class CardPreset {
  final String colorHex;
  final String format;
  const CardPreset(this.colorHex, this.format);
}

class BrochureItem {
  final String name;
  final String desc;
  final String colorHex;
  final String url;
  final String category;
  final bool isCustom;

  const BrochureItem(
    this.name,
    this.desc,
    this.colorHex,
    this.url,
    this.category, {
    this.isCustom = false,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'desc': desc,
        'color': colorHex,
        'url': url,
        'category': category,
      };

  factory BrochureItem.fromJson(Map<String, dynamic> json) => BrochureItem(
        (json['name'] as String?) ?? 'Markt',
        (json['desc'] as String?) ?? 'Eigener Prospekt-Link',
        (json['color'] as String?) ?? '#2F81F7',
        (json['url'] as String?) ?? '',
        (json['category'] as String?) ?? 'Sonstiges',
        isCustom: true,
      );
}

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
  'ALDI Nord': 'assets/logos/aldinord.png',
  'ALDI SÜD': 'assets/logos/aldisued.png',
  'Aral': 'assets/logos/aral.png',
  'C&A': 'assets/logos/ca.png',
  'dm': 'assets/logos/dm.png',
  'Douglas': 'assets/logos/douglas.png',
  'EDEKA': 'assets/logos/edeka.png',
  'Esso': 'assets/logos/esso.png',
  'H&M': 'assets/logos/hm.png',
  'Hornbach': 'assets/logos/hornbach.png',
  'IKEA Family': 'assets/logos/ikea.png',
  'Kaufland': 'assets/logos/kaufland.png',
  'Lidl Plus': 'assets/logos/lidl.png',
  'MediaMarkt': 'assets/logos/mediamarkt.png',
  'Netto mit dem Scottie': 'assets/logos/netto.png',
  'Netto': 'assets/logos/nettorot.png',
  'NORMA': 'assets/logos/norma.png',
  'OBI': 'assets/logos/obi.png',
  'PENNY': 'assets/logos/penny.png',
  'REWE': 'assets/logos/rewe.png',
  'Rossmann': 'assets/logos/rossmann.png',
  'Saturn': 'assets/logos/saturn.png',
  'Shell ClubSmart': 'assets/logos/shell.png',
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

const List<BrochureItem> brochuresList = [
  // Auto & Tanken
  BrochureItem('ADAC', 'Vorteilswelt & Mitgliederrabatte', '#FFCC00', 'https://www.adac.de/mitgliedschaft/vorteilswelt/', 'Auto & Tanken'),
  BrochureItem('Aral', 'Aktionen, Deals & Coupons', '#0066B2', 'https://www.aral.de/de/global/retail/aktionen.html', 'Auto & Tanken'),
  BrochureItem('Esso', 'Aktionen & Esso Extras', '#E30613', 'https://www.esso.de/de-de/promotions', 'Auto & Tanken'),
  BrochureItem('Shell ClubSmart', 'Prämien & Angebote', '#DD1D21', 'https://www.shell.de/punkten-und-sparen-mit-shell-clubsmart/punkte-einloesen.html', 'Auto & Tanken'),

  // Baumarkt & Garten
  BrochureItem('BAUHAUS', 'Aktuelle Angebote & Deals', '#E30613', 'https://www.bauhaus.info/ad/angebote', 'Baumarkt & Garten'),
  BrochureItem('hagebaumarkt', 'Aktuelle Werbung & Angebote', '#006633', 'https://www.hagebau.de/werbung/', 'Baumarkt & Garten'),
  BrochureItem('Hornbach', 'Prospekte & Kataloge', '#FF6600', 'https://www.hornbach.de/aktuelles/prospekte-und-kataloge/', 'Baumarkt & Garten'),
  BrochureItem('OBI', 'Aktueller OBI Prospekt', '#FF6600', 'https://www.obi.de/angebote/prospekt', 'Baumarkt & Garten'),
  BrochureItem('toom Baumarkt', 'Online-Blätterkatalog', '#E30613', 'https://toom.de/blaetterkatalog/', 'Baumarkt & Garten'),

  // Bonusprogramme
  BrochureItem('DeutschlandCard', 'Angebote & Prospekte (kaufDA)', '#005CA9', 'https://www.kaufda.de/Angebote/Deutschlandcard', 'Bonusprogramme'),
  BrochureItem('Payback', 'Coupons & Aktionen', '#0046AA', 'https://www.payback.de/coupons/info', 'Bonusprogramme'),

  // Bücher & Medien
  BrochureItem('Thalia', 'Bücher-Sale & Angebote', '#004B87', 'https://www.thalia.de/kategorie/sale-13896/', 'Bücher & Medien'),

  // Drogerie & Beauty
  BrochureItem('dm', 'Produkte, Tipps & Aktionen', '#0098A6', 'https://www.dm.de/', 'Drogerie & Beauty'),
  BrochureItem('Douglas', 'Aktuelle Angebote & Aktionen', '#00A99D', 'https://www.douglas.de/de/cp/angebote/angebote', 'Drogerie & Beauty'),
  BrochureItem('Müller', 'Prospekt- & Online-Angebote', '#E85D04', 'https://www.mueller.de/c/online-angebote/', 'Drogerie & Beauty'),
  BrochureItem('Rossmann', 'Prospekte & Angebote', '#E30613', 'https://www.rossmann.de/de/angebote', 'Drogerie & Beauty'),

  // Elektronik
  BrochureItem('MediaMarkt', 'Angebote & Aktionen', '#DF0000', 'https://www.mediamarkt.de/de/campaign/angebote-aktionen', 'Elektronik'),
  BrochureItem('Saturn', 'Angebote & Aktionen', '#E85D04', 'https://www.saturn.de/de/campaign/angebote-aktionen', 'Elektronik'),

  // Haustier
  BrochureItem('Fressnapf', 'Prospektangebote aus der Werbung', '#007A33', 'https://www.fressnapf.de/aktionen-angebote/aus-unserer-werbung/', 'Haustier'),

  // Mode & Sport
  BrochureItem('C&A', 'Sale & reduzierte Mode', '#005CA9', 'https://www.c-and-a.com/de/de/shop/sale', 'Mode & Sport'),
  BrochureItem('Deichmann', 'Sale & Schuhangebote', '#007A53', 'https://www.deichmann.com/de-de/c/sale-477', 'Mode & Sport'),
  BrochureItem('H&M', 'Sale & aktuelle Deals', '#CC071E', 'https://www2.hm.com/content/hmonline/de_de/home/sale.html', 'Mode & Sport'),
  BrochureItem('Intersport', 'Sport-Sale & Angebote', '#003399', 'https://www.intersport.de/d/sale', 'Mode & Sport'),
  BrochureItem('New Yorker', 'Aktuelle Kollektionen & Website', '#1A1A1A', 'https://www.newyorker.de/', 'Mode & Sport'),
  BrochureItem('Snipes', 'Sneaker & Streetwear im Sale', '#1A1A1A', 'https://www.snipes.com/de-de/c/sale-660', 'Mode & Sport'),

  // Möbel & Wohnen
  BrochureItem('IKEA Family', 'Angebote & IKEA Family', '#0058A3', 'https://www.ikea.com/de/de/offers/', 'Möbel & Wohnen'),
  BrochureItem('POCO', 'Highlights aus der Werbung', '#E30613', 'https://www.poco.de/c/allgemein/aktuelle-werbung/highlights-aus-der-werbung', 'Möbel & Wohnen'),
  BrochureItem('Roller', 'Alle aktuellen Prospekte', '#004B93', 'https://www.roller.de/prospekte', 'Möbel & Wohnen'),

  // Supermarkt & Discounter
  BrochureItem('ALDI Nord', 'Aktuelle Prospekte & Angebote', '#004B93', 'https://www.aldi-nord.de/prospekte.html', 'Supermarkt & Discounter'),
  BrochureItem('ALDI SÜD', 'Online-Prospekte der Woche', '#003B73', 'https://www.aldi-sued.de/prospekte', 'Supermarkt & Discounter'),
  BrochureItem('EDEKA', 'Angebote & Handzettel', '#00529B', 'https://www.edeka.de/eh/angebote.jsp', 'Supermarkt & Discounter'),
  BrochureItem('Globus', 'Angebote der Woche', '#F58220', 'https://produkte.globus.de/angebote-der-woche/', 'Supermarkt & Discounter'),
  BrochureItem('Kaufland', 'Aktuelle Filial-Prospekte', '#E10915', 'https://filiale.kaufland.de/prospekte.html', 'Supermarkt & Discounter'),
  BrochureItem('Lidl Plus', 'Aktions- & Sonderprospekte', '#0050AA', 'https://www.lidl.de/c/online-prospekte/s10005610', 'Supermarkt & Discounter'),
  BrochureItem('Marktkauf', 'Online-Prospekt der Woche', '#00529B', 'https://www.dein-marktkauf.de/online-prospekt', 'Supermarkt & Discounter'),
  BrochureItem('Netto', 'Online-Prospekte zum Blättern', '#D92B2B', 'https://www.netto-online.de/ueber-netto/Online-Prospekte.chtm', 'Supermarkt & Discounter'),
  BrochureItem('Netto mit dem Scottie', 'Prospekt & Angebote (kaufDA)', '#000000', 'https://www.kaufda.de/Geschaefte/Netto-Supermarkt', 'Supermarkt & Discounter'),
  BrochureItem('NORMA', 'Aktuelle Filialprospekte', '#E30613', 'https://www.norma-online.de/de/angebote/onlineprospekt/', 'Supermarkt & Discounter'),
  BrochureItem('PENNY', 'Angebote & Prospekt', '#CD1414', 'https://www.penny.de/angebote', 'Supermarkt & Discounter'),
  BrochureItem('REWE', 'Aktuelle Angebote der Woche', '#CC071E', 'https://www.rewe.de/angebote/nationale-angebote/', 'Supermarkt & Discounter'),
];

const List<String> colorPalette = [
  '#0050AA', '#0046AA', '#D92B2B', '#0098A6',
  '#CC071E', '#E30613', '#0058A3', '#FF6600',
  '#006633', '#FFCC00', '#F58220', '#1A1A1A',
];

String inferCategoryForName(String name) {
  final lower = name.trim().toLowerCase();
  for (final b in brochuresList) {
    if (b.name.toLowerCase() == lower) return b.category;
  }
  return 'Sonstiges';
}

String? findExactPresetKey(String input) {
  final lower = input.trim().toLowerCase();
  if (lower.isEmpty) return null;
  for (final key in cardPresets.keys) {
    if (key.toLowerCase() == lower) return key;
  }
  return null;
}

String normalizeForSort(String input) {
  return input
      .toLowerCase()
      .replaceAll('ä', 'ae')
      .replaceAll('ö', 'oe')
      .replaceAll('ü', 'ue')
      .replaceAll('ß', 'ss');
}

String formatDateDe(DateTime date) {
  final d = date.day.toString().padLeft(2, '0');
  final m = date.month.toString().padLeft(2, '0');
  return '$d.$m.${date.year}';
}

int daysUntilExpiry(DateTime expiresAt) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(expiresAt.year, expiresAt.month, expiresAt.day);
  return target.difference(today).inDays;
}

Widget? buildExpiryBadge(DateTime? expiresAt, AppColors colors, {bool compact = false}) {
  if (expiresAt == null) return null;
  final daysLeft = daysUntilExpiry(expiresAt);

  late final String text;
  late final Color color;
  if (daysLeft < 0) {
    text = 'Abgelaufen';
    color = dangerRed;
  } else if (daysLeft == 0) {
    text = 'Läuft heute ab';
    color = warningOrange;
  } else if (daysLeft <= 30) {
    text = compact ? 'Noch $daysLeft T.' : 'Läuft in $daysLeft Tagen ab';
    color = warningOrange;
  } else {
    if (compact) return null;
    text = 'Gültig bis ${formatDateDe(expiresAt)}';
    color = colors.textMuted;
  }

  return Container(
    padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 2 : 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: color.withValues(alpha: 0.45)),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: compact ? 10 : 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

Color parseHex(String hex) {
  final clean = hex.replaceAll('#', '');
  if (clean.length == 6) {
    return Color(int.parse('FF$clean', radix: 16));
  }
  return accentBlue;
}

bool isDarkColor(Color c) {
  final brightness = (c.r * 255 * 299 + c.g * 255 * 587 + c.b * 255 * 114) / 1000;
  return brightness < 165;
}

bool isValidEan13Checksum(String digits13) {
  if (digits13.length != 13 || !RegExp(r'^\d{13}$').hasMatch(digits13)) {
    return false;
  }
  int total = 0;
  for (int i = 0; i < 12; i++) {
    final d = int.parse(digits13[i]);
    total += d * (i % 2 == 0 ? 1 : 3);
  }
  final check = (10 - (total % 10)) % 10;
  return check == int.parse(digits13[12]);
}

(String, String) detectBarcodeFormat(String input) {
  final cleaned = input.trim();
  if (cleaned.isEmpty) {
    return ('CODE128', 'Nummer eingeben oder oben scannen');
  }
  if (RegExp(r'^\d+$').hasMatch(cleaned)) {
    if (cleaned.length == 12) {
      return ('EAN13', 'Erkannt: EAN-13 (12 Ziffern – 13. Prüfziffer wird automatisch ergänzt)');
    }
    if (cleaned.length == 13) {
      if (isValidEan13Checksum(cleaned)) {
        return ('EAN13', 'Erkannt: EAN-13 (13 Ziffern mit gültiger Prüfziffer)');
      }
      return ('CODE128', 'Erkannt: Code 128 (13 Ziffern, aber keine gültige EAN-13-Prüfziffer)');
    }
  }
  return ('CODE128', 'Erkannt: Code 128 (flexibler Strichcode für Buchstaben oder beliebige Länge)');
}

String getShortLabel(String name) {
  if (brandShort.containsKey(name)) return brandShort[name]!;
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.length >= 2) return (words[0][0] + words[1][0]).toUpperCase();
  if (words.isNotEmpty) return words[0].substring(0, words[0].length >= 2 ? 2 : 1).toUpperCase();
  return '?';
}

Uint8List? decodeBase64Safe(String base64Str) {
  if (base64Str.isEmpty) return null;
  try {
    return base64Decode(base64Str);
  } catch (_) {
    return null;
  }
}

class BrandBadge extends StatelessWidget {
  final String name;
  final String colorHex;
  final double size;

  const BrandBadge({super.key, required this.name, required this.colorHex, this.size = 46});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final logoPath = brandLogos[name];
    final bg = parseHex(colorHex);
    final fg = isDarkColor(bg) ? Colors.white : const Color(0xFF111827);
    final label = getShortLabel(name);
    final fontSize = label.length <= 2 ? size * 0.36 : (label.length == 3 ? size * 0.27 : size * 0.22);

    Widget fallbackBadge() => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(size * 0.28),
            border: Border.all(color: colors.borderSubtle.withValues(alpha: 0.4), width: 1),
          ),
          child: Text(
            label,
            style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: fontSize),
          ),
        );

    if (logoPath == null) {
      return fallbackBadge();
    }

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.1),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: colors.borderSubtle.withValues(alpha: 0.6), width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.18),
        child: Image.asset(
          logoPath,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => fallbackBadge(),
        ),
      ),
    );
  }
}

class KartenWalletApp extends StatefulWidget {
  const KartenWalletApp({super.key});

  @override
  State<KartenWalletApp> createState() => _KartenWalletAppState();
}

class _KartenWalletAppState extends State<KartenWalletApp> {
  static const String _themeModeKey = 'kartenwallet_theme_mode_v1';
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _loadThemeMode();
  }

  Future<void> _loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_themeModeKey);
    if (!mounted) return;
    setState(() {
      switch (saved) {
        case 'light':
          _themeMode = ThemeMode.light;
          break;
        case 'dark':
          _themeMode = ThemeMode.dark;
          break;
        default:
          _themeMode = ThemeMode.system;
      }
    });
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    final prefs = await SharedPreferences.getInstance();
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_themeModeKey, value);
  }

  @override
  Widget build(BuildContext context) {
    final darkTheme = ThemeData.dark().copyWith(
      scaffoldBackgroundColor: AppColors.dark.bgMain,
      colorScheme: const ColorScheme.dark(
        primary: accentBlue,
        surface: Color(0xFF161B22),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.dark.bgSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: AppColors.dark.textPrimary,
      ),
    );

    final lightTheme = ThemeData.light().copyWith(
      scaffoldBackgroundColor: AppColors.light.bgMain,
      colorScheme: const ColorScheme.light(
        primary: accentBlue,
        surface: Color(0xFFFFFFFF),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.light.bgSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: AppColors.light.textPrimary,
      ),
    );

    return MaterialApp(
      title: 'KartenWallet',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: _themeMode,
      home: HomeScreen(
        themeMode: _themeMode,
        onThemeModeChanged: _setThemeMode,
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  const HomeScreen({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const String _storageKey = 'kartenwallet_cards_v1';
  static const String _viewModeKey = 'kartenwallet_grid_view_v1';
  static const String _sortModeKey = 'kartenwallet_sort_mode_v1';
  static const String _appLockKey = 'kartenwallet_app_lock_v1';
  static const String _shoppingKey = 'kartenwallet_shopping_v1';
  static const String _historyKey = 'kartenwallet_shopping_history_v1';
  static const String _customBrochuresKey = 'kartenwallet_custom_brochures_v1';
  static const String _favBrochuresKey = 'kartenwallet_fav_brochures_v1';

  final LocalAuthentication _localAuth = LocalAuthentication();
  final QuickActions _quickActions = const QuickActions();
  final TextEditingController _shoppingCtrl = TextEditingController();

  StreamSubscription<Uri?>? _widgetClickSub;

  int _tabIndex = 0;
  bool _isGridView = false;
  CardSortMode _sortMode = CardSortMode.smart;
  bool _appLockEnabled = false;
  bool _isUnlocked = true;
  bool _isAuthenticating = false;
  bool _wentToBackground = false;

  List<LoyaltyCard> _cards = [];
  List<ShoppingItem> _shoppingItems = [];
  List<String> _shoppingHistory = [];
  List<BrochureItem> _customBrochures = [];
  Set<String> _favoriteBrochures = {};

  String _cardQuery = '';
  String _selectedFilter = 'Alle';
  String _brochureQuery = '';
  String? _selectedShoppingStore;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadState();
    _initQuickActions();
    _initHomeWidgetDeepLinks();
  }

  void _initQuickActions() {
    if (kIsWeb) return;
    _quickActions.initialize((String type) {
      if (!mounted) return;
      if (type == 'scan') {
        setState(() => _tabIndex = 0);
        _openCardForm();
      } else if (type == 'shopping') {
        setState(() => _tabIndex = 1);
      }
    });
    _quickActions.setShortcutItems(const [
      ShortcutItem(type: 'scan', localizedTitle: 'Karte hinzufügen'),
      ShortcutItem(type: 'shopping', localizedTitle: 'Einkaufsliste'),
    ]);
  }

  Future<void> _initHomeWidgetDeepLinks() async {
    if (kIsWeb) return;
    try {
      final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      _handleHomeWidgetUri(initialUri);
      _widgetClickSub = HomeWidget.widgetClicked.listen(_handleHomeWidgetUri);
    } catch (_) {}
  }

  void _handleHomeWidgetUri(Uri? uri) {
    if (uri == null || !mounted) return;
    final target = (uri.host.isNotEmpty ? uri.host : uri.path).toLowerCase();
    if (target == 'shopping' || target == '/shopping') {
      setState(() => _tabIndex = 1);
    }
  }

  int _compareSmart(LoyaltyCard a, LoyaltyCard b) {
    if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
    final aTime = a.lastUsedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final bTime = b.lastUsedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final timeCmp = bTime.compareTo(aTime);
    if (timeCmp != 0) return timeCmp;
    return normalizeForSort(a.name).compareTo(normalizeForSort(b.name));
  }

  Future<void> _syncHomeWidget() async {
    if (kIsWeb || _cards.isEmpty) return;
    try {
      final sorted = [..._cards]..sort(_compareSmart);
      final top = sorted.first;
      await HomeWidget.saveWidgetData<String>('widget_title', top.name);
      await HomeWidget.saveWidgetData<String>(
        'widget_subtitle',
        top.number.isNotEmpty ? '${top.format} • ${top.number}' : 'Foto gespeichert',
      );
      await HomeWidget.saveWidgetData<String>('widget_shopping_uri', 'kartenwallet://shopping');
      await HomeWidget.updateWidget(androidName: 'KartenWidgetProvider');
    } catch (_) {}
  }

  @override
  void dispose() {
    _widgetClickSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _shoppingCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (kIsWeb || !_appLockEnabled || _isAuthenticating) return;
    if (state == AppLifecycleState.paused) {
      _wentToBackground = true;
    } else if (state == AppLifecycleState.resumed && _wentToBackground) {
      _wentToBackground = false;
      setState(() => _isUnlocked = false);
      _authenticate();
    }
  }

  Future<bool> _authenticate() async {
    if (kIsWeb || _isAuthenticating) return true;
    setState(() => _isAuthenticating = true);
    try {
      final supported = await _localAuth.canCheckBiometrics || await _localAuth.isDeviceSupported();
      if (!supported) {
        if (mounted) setState(() => _isUnlocked = true);
        return true;
      }
      final ok = await _localAuth.authenticate(
        localizedReason: 'Bitte authentifiziere dich, um KartenWallet zu entsperren',
      );
      if (mounted) setState(() => _isUnlocked = ok);
      return ok;
    } catch (_) {
      return false;
    } finally {
      if (mounted) setState(() => _isAuthenticating = false);
    }
  }

  Future<void> _toggleAppLock() async {
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('App-Lock ist in der Web-Version nicht verfügbar.')),
      );
      return;
    }
    final supported = await _localAuth.canCheckBiometrics || await _localAuth.isDeviceSupported();
    if (!supported) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Auf diesem Gerät ist keine Sperre (PIN/Biometrie) eingerichtet.')),
        );
      }
      return;
    }

    final ok = await _localAuth.authenticate(
      localizedReason: _appLockEnabled
          ? 'Bestätige zum Deaktivieren des App-Locks'
          : 'Bestätige zum Aktivieren des App-Locks',
    );
    if (!ok) return;

    final next = !_appLockEnabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_appLockKey, next);
    if (!mounted) return;
    setState(() {
      _appLockEnabled = next;
      _isUnlocked = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(next ? 'App-Lock aktiviert' : 'App-Lock deaktiviert')),
    );
  }

  List<LoyaltyCard> _defaultCards() => [
        LoyaltyCard(id: 1, name: 'Lidl Plus', number: '70561234567890', format: 'QR', colorHex: '#0050AA', category: 'Supermarkt & Discounter'),
        LoyaltyCard(id: 2, name: 'Payback', number: '2401234567890', format: 'EAN13', colorHex: '#0046AA', category: 'Bonusprogramme'),
        LoyaltyCard(id: 3, name: 'Netto', number: '4012345678901', format: 'CODE128', colorHex: '#D92B2B', category: 'Supermarkt & Discounter'),
        LoyaltyCard(id: 4, name: 'dm', number: '9001234567890', format: 'CODE128', colorHex: '#0098A6', category: 'Drogerie & Beauty'),
      ];

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final savedGrid = prefs.getBool(_viewModeKey) ?? false;
    final savedSort = prefs.getString(_sortModeKey);
    final savedLock = !kIsWeb && (prefs.getBool(_appLockKey) ?? false);
    final raw = prefs.getString(_storageKey);
    final rawShopping = prefs.getString(_shoppingKey);
    final rawBrochures = prefs.getString(_customBrochuresKey);

    List<LoyaltyCard> loaded;
    if (raw == null || raw.isEmpty) {
      loaded = _defaultCards();
      await prefs.setString(_storageKey, jsonEncode(loaded.map((c) => c.toJson()).toList()));
    } else {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        loaded = decoded.map((e) => LoyaltyCard.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {
        loaded = _defaultCards();
      }
    }

    List<ShoppingItem> shopping = [];
    if (rawShopping != null && rawShopping.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawShopping) as List<dynamic>;
        shopping = decoded.map((e) => ShoppingItem.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {
        shopping = [];
      }
    }

    List<BrochureItem> customBrochures = [];
    if (rawBrochures != null && rawBrochures.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawBrochures) as List<dynamic>;
        customBrochures = decoded.map((e) => BrochureItem.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {
        customBrochures = [];
      }
    }

    if (!mounted) return;
    setState(() {
      _isGridView = savedGrid;
      _sortMode = switch (savedSort) {
        'mostUsed' => CardSortMode.mostUsed,
        'manual' => CardSortMode.manual,
        _ => CardSortMode.smart,
      };
      _appLockEnabled = savedLock;
      _isUnlocked = !savedLock;
      _cards = loaded;
      _shoppingItems = shopping;
      _shoppingHistory = prefs.getStringList(_historyKey) ?? [];
      _customBrochures = customBrochures;
      _favoriteBrochures = (prefs.getStringList(_favBrochuresKey) ?? []).toSet();
    });

    _notifyExpiringCards();
    await _syncHomeWidget();

    if (savedLock) {
      _authenticate();
    }
  }

  void _notifyExpiringCards() {
    final soon = _cards.where((c) {
      final exp = c.expiresAt;
      if (exp == null) return false;
      final d = daysUntilExpiry(exp);
      return d >= 0 && d <= 7;
    }).toList();
    if (soon.isEmpty || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            soon.length == 1
                ? 'Hinweis: „${soon.first.name}“ läuft in ${daysUntilExpiry(soon.first.expiresAt!)} Tagen ab.'
                : 'Hinweis: ${soon.length} Karten laufen in den nächsten 7 Tagen ab.',
          ),
        ),
      );
    });
  }

  Future<void> _saveCards() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_cards.map((c) => c.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
    await _syncHomeWidget();
  }

  Future<void> _saveShopping() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_shoppingKey, jsonEncode(_shoppingItems.map((e) => e.toJson()).toList()));
    await prefs.setStringList(_historyKey, _shoppingHistory);
  }

  Future<void> _saveBrochurePrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _customBrochuresKey,
      jsonEncode(_customBrochures.map((e) => e.toJson()).toList()),
    );
    await prefs.setStringList(_favBrochuresKey, _favoriteBrochures.toList());
  }

  Future<void> _toggleViewMode() async {
    HapticFeedback.selectionClick();
    setState(() => _isGridView = !_isGridView);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_viewModeKey, _isGridView);
  }

  Future<void> _cycleSortMode() async {
    HapticFeedback.selectionClick();
    final next = switch (_sortMode) {
      CardSortMode.smart => CardSortMode.mostUsed,
      CardSortMode.mostUsed => CardSortMode.manual,
      CardSortMode.manual => CardSortMode.smart,
    };
    setState(() => _sortMode = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sortModeKey, next.name);
    if (!mounted) return;
    final msg = switch (next) {
      CardSortMode.smart => 'Sortierung: Favoriten & zuletzt genutzt',
      CardSortMode.mostUsed => 'Sortierung: Meistgenutzte Karten zuerst',
      CardSortMode.manual => 'Manuelle Reihenfolge – Karten per Ziehen sortieren',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _toggleFavorite(LoyaltyCard card) async {
    HapticFeedback.lightImpact();
    final idx = _cards.indexWhere((c) => c.id == card.id);
    if (idx < 0) return;
    final updated = _cards[idx].copyWith(isFavorite: !_cards[idx].isFavorite);
    setState(() => _cards[idx] = updated);
    await _saveCards();
  }

  Future<void> _updateCardBalance(LoyaltyCard card, String newBalance) async {
    final idx = _cards.indexWhere((c) => c.id == card.id);
    if (idx < 0) return;
    setState(() => _cards[idx] = _cards[idx].copyWith(balance: newBalance));
    await _saveCards();
  }

  void _showUndoSnackBar(String label, VoidCallback onUndo) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(label),
        action: SnackBarAction(
          label: 'Rückgängig',
          onPressed: () {
            HapticFeedback.lightImpact();
            onUndo();
          },
        ),
      ),
    );
  }

  Future<void> _openBackupSheet() async {
    final colors = AppColors.of(context);
    final importCtrl = TextEditingController();
    final exportJson = const JsonEncoder.withIndent('  ')
        .convert(_cards.map((c) => c.toJson()).toList());

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Backup & Übertragung',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: colors.textPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                'Sichere alle ${_cards.length} Karten als JSON oder kompaktes Paket für Handy & Web.',
                style: TextStyle(color: colors.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: exportJson));
                        HapticFeedback.mediumImpact();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Backup-JSON in Zwischenablage kopiert')),
                        );
                      },
                      icon: const Icon(Icons.copy_all_rounded, size: 18),
                      label: const Text('JSON kopieren'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accentBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final encoded = base64Encode(utf8.encode(exportJson));
                        Clipboard.setData(ClipboardData(text: encoded));
                        HapticFeedback.lightImpact();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Kompaktes Backup-Paket kopiert')),
                        );
                      },
                      icon: const Icon(Icons.archive_outlined, size: 18),
                      label: const Text('Paket kopieren'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.textPrimary,
                        side: BorderSide(color: colors.borderSubtle),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Backup einfügen (Import)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colors.textPrimary),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: importCtrl,
                maxLines: 5,
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: 'JSON-Backup oder Paket hier einfügen...',
                  filled: true,
                  fillColor: colors.bgMain,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final ok = await _importCardsJson(importCtrl.text, replace: false);
                        if (ok && sheetCtx.mounted) Navigator.pop(sheetCtx);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.textPrimary,
                        side: BorderSide(color: colors.borderSubtle),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Zusammenführen'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final ok = await _importCardsJson(importCtrl.text, replace: true);
                        if (ok && sheetCtx.mounted) Navigator.pop(sheetCtx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: dangerRed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Alle ersetzen'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    importCtrl.dispose();
  }

  Future<bool> _importCardsJson(String rawText, {required bool replace}) async {
    var trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte zuerst ein Backup einfügen.')),
      );
      return false;
    }

    if (!trimmed.startsWith('[') && !trimmed.startsWith('{')) {
      try {
        trimmed = utf8.decode(base64Decode(trimmed));
      } catch (_) {}
    }

    try {
      final decoded = jsonDecode(trimmed);
      final List<dynamic> list = decoded is List
          ? decoded
          : (decoded is Map<String, dynamic> ? [decoded] : throw const FormatException('Ungültiges Format'));

      final parsed = list
          .map((e) => LoyaltyCard.fromJson(e as Map<String, dynamic>))
          .toList();

      if (parsed.isEmpty) {
        throw const FormatException('Keine Karten im Backup gefunden');
      }

      setState(() {
        if (replace) {
          _cards = parsed;
        } else {
          int nextId = _cards.isEmpty
              ? 1
              : _cards.map((c) => c.id).reduce((a, b) => a > b ? a : b) + 1;
          for (final card in parsed) {
            final alreadyExists = _cards.any(
              (c) => c.name.toLowerCase() == card.name.toLowerCase() && c.number == card.number,
            );
            if (!alreadyExists) {
              _cards.add(card.copyWith(id: nextId++));
            }
          }
        }
      });
      await _saveCards();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              replace
                  ? '${parsed.length} Karten wiederhergestellt.'
                  : 'Backup zusammengeführt.',
            ),
          ),
        );
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import fehlgeschlagen: $e')),
        );
      }
      return false;
    }
  }

  Future<void> _openCardDetail(LoyaltyCard card) async {
    HapticFeedback.selectionClick();
    final idx = _cards.indexWhere((c) => c.id == card.id);
    final updatedCard = card.copyWith(
      lastUsedAt: DateTime.now(),
      usageCount: card.usageCount + 1,
    );
    if (idx >= 0) {
      setState(() => _cards[idx] = updatedCard);
      await _saveCards();
    }

    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CardDetailScreen(
          card: updatedCard,
          onToggleFavorite: () => _toggleFavorite(updatedCard),
          onBalanceChanged: (b) => _updateCardBalance(updatedCard, b),
          onEdit: () {
            Navigator.of(context).pop();
            final current = _cards.firstWhere((c) => c.id == card.id, orElse: () => updatedCard);
            _openCardForm(existing: current);
          },
          onDelete: () async {
            final removedIdx = _cards.indexWhere((c) => c.id == card.id);
            if (removedIdx < 0) return;
            final removed = _cards[removedIdx];
            setState(() => _cards.removeAt(removedIdx));
            await _saveCards();
            if (mounted) Navigator.of(context).pop();
            _showUndoSnackBar('„${removed.name}“ gelöscht', () async {
              setState(() => _cards.insert(removedIdx.clamp(0, _cards.length), removed));
              await _saveCards();
            });
          },
        ),
      ),
    );
  }

  Future<void> _openCardForm({LoyaltyCard? existing, String? initialName}) async {
    final colors = AppColors.of(context);
    final result = await showModalBottomSheet<LoyaltyCard>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => CardFormSheet(
        existing: existing,
        initialName: initialName,
        nextId: _cards.isEmpty ? 1 : _cards.map((c) => c.id).reduce((a, b) => a > b ? a : b) + 1,
      ),
    );

    if (result != null) {
      setState(() {
        final idx = _cards.indexWhere((c) => c.id == result.id);
        if (idx >= 0) {
          _cards[idx] = result;
        } else {
          _cards.add(result);
        }
      });
      await _saveCards();
    }
  }

  Future<void> _openBrochure(String url) async {
    final uri = Uri.parse(url);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Link konnte nicht im Browser geöffnet werden.')),
      );
    }
  }

  Future<void> _addCustomBrochureDialog() async {
    final colors = AppColors.of(context);
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    String cat = cardCategories.first;

    final item = await showDialog<BrochureItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: colors.bgSurface,
          title: const Text('Eigenen Prospekt-Link hinzufügen'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Markt / Name', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(labelText: 'URL (https://...)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: cat,
                  decoration: const InputDecoration(labelText: 'Kategorie', border: OutlineInputBorder()),
                  items: cardCategories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => cat = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
            ElevatedButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                var url = urlCtrl.text.trim();
                if (name.isEmpty || url.isEmpty) return;
                if (!url.startsWith('http')) url = 'https://$url';
                Navigator.pop(ctx, BrochureItem(name, 'Eigener Link', '#2F81F7', url, cat, isCustom: true));
              },
              style: ElevatedButton.styleFrom(backgroundColor: accentBlue, foregroundColor: Colors.white),
              child: const Text('Hinzufügen'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    urlCtrl.dispose();
    if (item != null) {
      HapticFeedback.lightImpact();
      setState(() {
        _customBrochures.add(item);
        _favoriteBrochures.add(item.name);
      });
      await _saveBrochurePrefs();
    }
  }

  Future<void> _addShoppingItem([String? presetTitle]) async {
    final text = (presetTitle ?? _shoppingCtrl.text).trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      _shoppingItems.insert(
        0,
        ShoppingItem(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          title: text,
          storeName: _selectedShoppingStore ?? '',
        ),
      );
      if (presetTitle == null) _shoppingCtrl.clear();
      _shoppingHistory.removeWhere((e) => e.toLowerCase() == text.toLowerCase());
      _shoppingHistory.insert(0, text);
      if (_shoppingHistory.length > 10) {
        _shoppingHistory = _shoppingHistory.take(10).toList();
      }
    });
    await _saveShopping();
  }

  void _openCardForStore(String storeName) {
    final match = _cards.where((c) => c.name.toLowerCase().contains(storeName.toLowerCase())).toList();
    if (match.isNotEmpty) {
      _openCardDetail(match.first);
    } else {
      setState(() => _tabIndex = 0);
      _openCardForm(initialName: storeName);
    }
  }

  IconData _themeModeIcon() {
    return switch (widget.themeMode) {
      ThemeMode.light => Icons.light_mode_rounded,
      ThemeMode.dark => Icons.dark_mode_rounded,
      ThemeMode.system => Icons.brightness_auto_rounded,
    };
  }

  Widget _buildThemeMenu(AppColors colors) {
    return PopupMenuButton<ThemeMode>(
      tooltip: 'Darstellung wechseln',
      initialValue: widget.themeMode,
      color: colors.bgElevated,
      icon: Icon(_themeModeIcon(), color: colors.textMuted),
      onSelected: widget.onThemeModeChanged,
      itemBuilder: (_) => [
        PopupMenuItem(
          value: ThemeMode.system,
          child: Row(
            children: [
              Icon(
                Icons.brightness_auto_rounded,
                size: 18,
                color: widget.themeMode == ThemeMode.system ? accentBlue : colors.textMuted,
              ),
              const SizedBox(width: 10),
              const Text('Systemstandard'),
            ],
          ),
        ),
        PopupMenuItem(
          value: ThemeMode.light,
          child: Row(
            children: [
              Icon(
                Icons.light_mode_rounded,
                size: 18,
                color: widget.themeMode == ThemeMode.light ? accentBlue : colors.textMuted,
              ),
              const SizedBox(width: 10),
              const Text('Hell (Light Mode)'),
            ],
          ),
        ),
        PopupMenuItem(
          value: ThemeMode.dark,
          child: Row(
            children: [
              Icon(
                Icons.dark_mode_rounded,
                size: 18,
                color: widget.themeMode == ThemeMode.dark ? accentBlue : colors.textMuted,
              ),
              const SizedBox(width: 10),
              const Text('Dunkel (Dark Mode)'),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    if (_appLockEnabled && !_isUnlocked) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline_rounded, size: 64, color: accentBlue),
                const SizedBox(height: 18),
                Text(
                  'KartenWallet ist gesperrt',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: colors.textPrimary),
                ),
                const SizedBox(height: 8),
                Text(
                  'Entsperre die App mit Fingerabdruck, Gesichtserkennung oder Geräte-PIN.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textMuted, fontSize: 14),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _isAuthenticating ? null : _authenticate,
                  icon: const Icon(Icons.fingerprint),
                  label: const Text('Entsperren', style: TextStyle(fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accentBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final titleText = switch (_tabIndex) {
      0 => 'KartenWallet',
      1 => 'Einkaufsliste',
      _ => 'Prospekte',
    };

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        toolbarHeight: 60,
        leading: !kIsWeb
            ? IconButton(
                onPressed: _toggleAppLock,
                tooltip: _appLockEnabled ? 'App-Lock deaktivieren' : 'App-Lock aktivieren',
                icon: Icon(
                  _appLockEnabled ? Icons.lock_rounded : Icons.lock_open_rounded,
                  color: _appLockEnabled ? accentBlue : colors.textMuted,
                ),
              )
            : null,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(right: 8),
              decoration: const BoxDecoration(color: accentBlue, shape: BoxShape.circle),
            ),
            Text(
              titleText,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 20,
                letterSpacing: 0.3,
                color: colors.textPrimary,
              ),
            ),
          ],
        ),
        actions: [
          if (_tabIndex == 0)
            IconButton(
              onPressed: _openBackupSheet,
              tooltip: 'Backup (Export / Import)',
              icon: Icon(Icons.backup_outlined, color: colors.textMuted),
            ),
          if (_tabIndex == 2)
            IconButton(
              onPressed: _addCustomBrochureDialog,
              tooltip: 'Eigenen Prospekt-Link hinzufügen',
              icon: Icon(Icons.add_link_rounded, color: colors.textMuted),
            ),
          _buildThemeMenu(colors),
          if (_tabIndex == 0)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: IconButton(
                onPressed: _toggleViewMode,
                tooltip: _isGridView ? 'Listenansicht' : 'Kachelansicht',
                icon: Icon(
                  _isGridView ? Icons.view_agenda_outlined : Icons.grid_view_rounded,
                  color: colors.textMuted,
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: colors.borderSubtle.withValues(alpha: 0.7), height: 1),
        ),
      ),
      body: switch (_tabIndex) {
        0 => _buildCardsTab(colors),
        1 => _buildShoppingTab(colors),
        _ => _buildBrochuresTab(colors),
      },
      floatingActionButton: _tabIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () => _openCardForm(),
              backgroundColor: accentBlue,
              foregroundColor: Colors.white,
              elevation: 3,
              icon: const Icon(Icons.add),
              label: const Text('Neue Karte', style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        backgroundColor: colors.bgSurface,
        indicatorColor: accentBlue.withValues(alpha: 0.22),
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) {
          HapticFeedback.selectionClick();
          setState(() => _tabIndex = i);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.credit_card_outlined),
            selectedIcon: Icon(Icons.credit_card, color: accentBlue),
            label: 'Karten',
          ),
          NavigationDestination(
            icon: Icon(Icons.checklist_rounded),
            selectedIcon: Icon(Icons.checklist_rounded, color: accentBlue),
            label: 'Einkauf',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book, color: accentBlue),
            label: 'Prospekte',
          ),
        ],
      ),
    );
  }

  Widget _buildCardsTab(AppColors colors) {
    final usedCategories = _cards.map((c) => c.category).toSet().toList()
      ..sort((a, b) => normalizeForSort(a).compareTo(normalizeForSort(b)));
    final hasFavorites = _cards.any((c) => c.isFavorite);
    final filterOptions = [
      'Alle',
      if (hasFavorites) 'Favoriten',
      ...usedCategories,
    ];

    final activeFilter = filterOptions.contains(_selectedFilter) ? _selectedFilter : 'Alle';

    final q = _cardQuery.trim().toLowerCase();
    final filtered = _cards.where((c) {
      if (activeFilter == 'Favoriten' && !c.isFavorite) return false;
      if (activeFilter != 'Alle' && activeFilter != 'Favoriten' && c.category != activeFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.number.toLowerCase().contains(q) ||
          c.note.toLowerCase().contains(q) ||
          c.balance.toLowerCase().contains(q) ||
          c.category.toLowerCase().contains(q);
    }).toList();

    if (_sortMode == CardSortMode.smart) {
      filtered.sort(_compareSmart);
    } else if (_sortMode == CardSortMode.mostUsed) {
      filtered.sort((a, b) {
        final cmp = b.usageCount.compareTo(a.usageCount);
        if (cmp != 0) return cmp;
        return _compareSmart(a, b);
      });
    }

    final canReorder = _sortMode == CardSortMode.manual && !_isGridView && activeFilter == 'Alle' && q.isEmpty;
    final sortLabel = switch (_sortMode) {
      CardSortMode.smart => 'Smart',
      CardSortMode.mostUsed => 'Oft',
      CardSortMode.manual => 'Manuell',
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _cardQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Karte, Nummer oder Notiz suchen...',
                    hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                    prefixIcon: Icon(Icons.search_rounded, color: colors.textMuted),
                    filled: true,
                    fillColor: colors.bgSurface,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: colors.borderSubtle.withValues(alpha: 0.8)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: colors.borderSubtle.withValues(alpha: 0.8)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: accentBlue),
                    ),
                  ),
                ),
              ),
              if (!_isGridView) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _cycleSortMode,
                  icon: Icon(
                    _sortMode == CardSortMode.manual ? Icons.drag_indicator_rounded : Icons.swap_vert_rounded,
                    size: 18,
                    color: _sortMode == CardSortMode.smart ? colors.textMuted : accentBlue,
                  ),
                  label: Text(
                    sortLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _sortMode == CardSortMode.smart ? colors.textPrimary : accentBlue,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: colors.bgSurface,
                    side: BorderSide(
                      color: _sortMode == CardSortMode.smart ? colors.borderSubtle : accentBlue,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (filterOptions.length > 1)
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              itemCount: filterOptions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final option = filterOptions[i];
                final isSelected = option == activeFilter;
                return ChoiceChip(
                  label: Text(option),
                  selected: isSelected,
                  onSelected: (_) => setState(() => _selectedFilter = option),
                  showCheckmark: false,
                  backgroundColor: colors.bgSurface,
                  selectedColor: accentBlue.withValues(alpha: 0.2),
                  side: BorderSide(
                    color: isSelected ? accentBlue : colors.borderSubtle.withValues(alpha: 0.8),
                  ),
                  labelStyle: TextStyle(
                    color: isSelected ? colors.textPrimary : colors.textMuted,
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                );
              },
            ),
          ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text('Keine Karten gefunden', style: TextStyle(color: colors.textMuted)),
                )
              : _isGridView
                  ? _buildCardGrid(filtered, colors)
                  : (canReorder
                      ? _buildReorderableCardList(colors)
                      : _buildCardList(filtered, colors)),
        ),
      ],
    );
  }

  Widget _buildCardRow(LoyaltyCard card, AppColors colors, {Widget? trailingExtra}) {
    final subtitle = card.number.isNotEmpty
        ? '${card.format}  •  ${card.number}${card.hasImage ? "  •  Bild" : ""}'
        : 'Foto / Screenshot';
    final expiryBadge = buildExpiryBadge(card.expiresAt, colors, compact: true);

    return Material(
      color: colors.bgElevated,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openCardDetail(card),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: card.isFavorite
                  ? favoriteGold.withValues(alpha: 0.6)
                  : colors.borderSubtle.withValues(alpha: 0.75),
            ),
          ),
          child: Row(
            children: [
              BrandBadge(name: card.name, colorHex: card.colorHex, size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            card.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (card.usageCount > 0) ...[
                          const SizedBox(width: 6),
                          Text(
                            '${card.usageCount}×',
                            style: TextStyle(color: colors.textMuted, fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ],
                        if (card.balance.trim().isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: successGreen.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: successGreen.withValues(alpha: 0.5)),
                            ),
                            child: Text(
                              card.balance.trim(),
                              style: const TextStyle(
                                color: successGreen,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        if (expiryBadge != null) ...[
                          const SizedBox(width: 6),
                          expiryBadge,
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                    if (card.note.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        card.note.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colors.highlightBlue, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
              if (card.hasImage)
                const Padding(
                  padding: EdgeInsets.only(right: 2),
                  child: Icon(Icons.image_outlined, color: accentBlue, size: 18),
                ),
              IconButton(
                onPressed: () => _toggleFavorite(card),
                tooltip: card.isFavorite ? 'Aus Favoriten entfernen' : 'Als Favorit markieren',
                icon: Icon(
                  card.isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                  color: card.isFavorite ? favoriteGold : colors.textMuted,
                ),
              ),
              ?trailingExtra,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardList(List<LoyaltyCard> filtered, AppColors colors) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      itemCount: filtered.length,
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _buildCardRow(filtered[i], colors),
      ),
    );
  }

  Widget _buildReorderableCardList(AppColors colors) {
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      itemCount: _cards.length,
      onReorderItem: (oldIndex, newIndex) async {
        setState(() {
          final moved = _cards.removeAt(oldIndex);
          _cards.insert(newIndex, moved);
        });
        await _saveCards();
      },
      itemBuilder: (_, i) {
        final card = _cards[i];
        return Padding(
          key: ValueKey('card_${card.id}'),
          padding: const EdgeInsets.only(bottom: 10),
          child: _buildCardRow(
            card,
            colors,
            trailingExtra: ReorderableDragStartListener(
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(Icons.drag_handle_rounded, color: colors.textMuted),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCardGrid(List<LoyaltyCard> filtered, AppColors colors) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      itemCount: filtered.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.0,
      ),
      itemBuilder: (_, i) {
        final card = filtered[i];
        final cardAccent = parseHex(card.colorHex);
        final formatLabel = card.number.isNotEmpty ? card.format : 'FOTO';
        final expiryBadge = buildExpiryBadge(card.expiresAt, colors, compact: true);

        return Material(
          color: colors.bgElevated,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openCardDetail(card),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: card.isFavorite
                      ? favoriteGold.withValues(alpha: 0.6)
                      : colors.borderSubtle.withValues(alpha: 0.75),
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: -8,
                    right: -8,
                    child: IconButton(
                      onPressed: () => _toggleFavorite(card),
                      tooltip: card.isFavorite ? 'Aus Favoriten entfernen' : 'Als Favorit markieren',
                      iconSize: 20,
                      icon: Icon(
                        card.isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                        color: card.isFavorite ? favoriteGold : colors.textMuted,
                      ),
                    ),
                  ),
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 32,
                          height: 3,
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: cardAccent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        BrandBadge(name: card.name, colorHex: card.colorHex, size: 52),
                        const SizedBox(height: 10),
                        Text(
                          card.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              card.balance.trim().isNotEmpty ? card.balance.trim() : formatLabel,
                              style: TextStyle(
                                color: card.balance.trim().isNotEmpty ? successGreen : colors.textMuted,
                                fontSize: 11,
                                fontWeight: card.balance.trim().isNotEmpty ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                            if (card.hasImage) ...[
                              const SizedBox(width: 5),
                              const Icon(Icons.image_outlined, color: accentBlue, size: 13),
                            ],
                          ],
                        ),
                        if (expiryBadge != null) ...[
                          const SizedBox(height: 6),
                          expiryBadge,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildShoppingTab(AppColors colors) {
    final storeNames = _cards.map((c) => c.name).toSet().toList()..sort();
    final checkedCount = _shoppingItems.where((e) => e.checked).length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _shoppingCtrl,
                  onSubmitted: (_) => _addShoppingItem(),
                  decoration: InputDecoration(
                    hintText: 'Artikel hinzufügen (z. B. Milch, Brot)...',
                    hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                    filled: true,
                    fillColor: colors.bgSurface,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: colors.borderSubtle.withValues(alpha: 0.8)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: colors.borderSubtle.withValues(alpha: 0.8)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: accentBlue),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: () => _addShoppingItem(),
                style: IconButton.styleFrom(backgroundColor: accentBlue, foregroundColor: Colors.white),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        if (storeNames.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ChoiceChip(
                  label: const Text('Kein Markt'),
                  selected: _selectedShoppingStore == null,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _selectedShoppingStore = null),
                ),
                ...storeNames.map((s) => Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text(s),
                        selected: _selectedShoppingStore == s,
                        showCheckmark: false,
                        selectedColor: accentBlue.withValues(alpha: 0.2),
                        onSelected: (_) => setState(() => _selectedShoppingStore = s),
                      ),
                    )),
              ],
            ),
          ),
        if (_shoppingHistory.isNotEmpty)
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
              itemCount: _shoppingHistory.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) => ActionChip(
                label: Text('+ ${_shoppingHistory[i]}', style: const TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
                onPressed: () => _addShoppingItem(_shoppingHistory[i]),
              ),
            ),
          ),
        if (checkedCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  final backup = [..._shoppingItems];
                  setState(() => _shoppingItems.removeWhere((e) => e.checked));
                  await _saveShopping();
                  _showUndoSnackBar('$checkedCount erledigte entfernt', () async {
                    setState(() => _shoppingItems = backup);
                    await _saveShopping();
                  });
                },
                icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                label: Text('$checkedCount erledigte entfernen'),
              ),
            ),
          ),
        Expanded(
          child: _shoppingItems.isEmpty
              ? Center(
                  child: Text('Einkaufsliste ist leer', style: TextStyle(color: colors.textMuted)),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                  itemCount: _shoppingItems.length,
                  itemBuilder: (_, i) {
                    final item = _shoppingItems[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: colors.bgElevated,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.borderSubtle.withValues(alpha: 0.75)),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            leading: Checkbox(
                              value: item.checked,
                              activeColor: accentBlue,
                              onChanged: (val) async {
                                HapticFeedback.selectionClick();
                                setState(() => _shoppingItems[i] = item.copyWith(checked: val ?? false));
                                await _saveShopping();
                              },
                            ),
                            title: Text(
                              item.title,
                              style: TextStyle(
                                color: item.checked ? colors.textMuted : colors.textPrimary,
                                decoration: item.checked ? TextDecoration.lineThrough : null,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: item.storeName.isNotEmpty
                                ? InkWell(
                                    onTap: () => _openCardForStore(item.storeName),
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        'Karte: ${item.storeName} →',
                                        style: TextStyle(color: colors.highlightBlue, fontSize: 12, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  )
                                : null,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.remove, size: 17),
                                  onPressed: item.quantity <= 1
                                      ? null
                                      : () async {
                                          HapticFeedback.selectionClick();
                                          setState(() => _shoppingItems[i] = item.copyWith(quantity: item.quantity - 1));
                                          await _saveShopping();
                                        },
                                ),
                                Text('${item.quantity}×', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.add, size: 17),
                                  onPressed: () async {
                                    HapticFeedback.selectionClick();
                                    setState(() => _shoppingItems[i] = item.copyWith(quantity: item.quantity + 1));
                                    await _saveShopping();
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () async {
                                    final removed = _shoppingItems[i];
                                    setState(() => _shoppingItems.removeAt(i));
                                    await _saveShopping();
                                    _showUndoSnackBar('„${removed.title}“ gelöscht', () async {
                                      setState(() => _shoppingItems.insert(i.clamp(0, _shoppingItems.length), removed));
                                      await _saveShopping();
                                    });
                                  },
                                  icon: Icon(Icons.delete_outline, color: colors.textMuted, size: 20),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildBrochuresTab(AppColors colors) {
    final q = _brochureQuery.trim().toLowerCase();
    final combined = [..._customBrochures, ...brochuresList];
    final filtered = combined
        .where((b) =>
            b.name.toLowerCase().contains(q) ||
            b.desc.toLowerCase().contains(q) ||
            b.category.toLowerCase().contains(q))
        .toList();

    final pinned = filtered.where((b) => _favoriteBrochures.contains(b.name)).toList()
      ..sort((a, b) => normalizeForSort(a.name).compareTo(normalizeForSort(b.name)));
    final unpinned = filtered.where((b) => !_favoriteBrochures.contains(b.name)).toList();

    final Map<String, List<BrochureItem>> grouped = {};
    for (final item in unpinned) {
      grouped.putIfAbsent(item.category, () => []).add(item);
    }

    final sortedCategories = grouped.keys.toList()
      ..sort((a, b) => normalizeForSort(a).compareTo(normalizeForSort(b)));

    for (final cat in sortedCategories) {
      grouped[cat]!.sort((a, b) => normalizeForSort(a.name).compareTo(normalizeForSort(b.name)));
    }

    final List<Object> rows = [];
    if (pinned.isNotEmpty) {
      rows.add('Angepinnt');
      rows.addAll(pinned);
    }
    for (final cat in sortedCategories) {
      rows.add(cat);
      rows.addAll(grouped[cat]!);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: TextField(
            onChanged: (v) => setState(() => _brochureQuery = v),
            decoration: InputDecoration(
              hintText: 'Laden oder Kategorie suchen...',
              hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
              prefixIcon: Icon(Icons.search_rounded, color: colors.textMuted),
              filled: true,
              fillColor: colors.bgSurface,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.borderSubtle.withValues(alpha: 0.8)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.borderSubtle.withValues(alpha: 0.8)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: accentBlue),
              ),
            ),
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Text('Keine Prospekte gefunden', style: TextStyle(color: colors.textMuted)),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final entry = rows[i];
                    if (entry is String) {
                      return Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 2 : 16, bottom: 8, left: 4),
                        child: Text(
                          entry,
                          style: TextStyle(
                            color: colors.highlightBlue,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      );
                    }

                    final item = entry as BrochureItem;
                    final isPinned = _favoriteBrochures.contains(item.name);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: colors.bgElevated,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _openBrochure(item.url),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isPinned
                                    ? accentBlue.withValues(alpha: 0.5)
                                    : colors.borderSubtle.withValues(alpha: 0.75),
                              ),
                            ),
                            child: Row(
                              children: [
                                BrandBadge(name: item.name, colorHex: item.colorHex, size: 42),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: TextStyle(
                                          color: colors.textPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        item.desc,
                                        style: TextStyle(color: colors.textMuted, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: isPinned ? 'Lösen' : 'Oben anpinnen',
                                  onPressed: () async {
                                    HapticFeedback.lightImpact();
                                    setState(() {
                                      if (isPinned) {
                                        _favoriteBrochures.remove(item.name);
                                      } else {
                                        _favoriteBrochures.add(item.name);
                                      }
                                    });
                                    await _saveBrochurePrefs();
                                  },
                                  icon: Icon(
                                    isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                                    size: 19,
                                    color: isPinned ? accentBlue : colors.textMuted,
                                  ),
                                ),
                                if (item.isCustom)
                                  IconButton(
                                    tooltip: 'Eigenen Link löschen',
                                    onPressed: () async {
                                      setState(() {
                                        _customBrochures.removeWhere((b) => b.name == item.name && b.url == item.url);
                                        _favoriteBrochures.remove(item.name);
                                      });
                                      await _saveBrochurePrefs();
                                    },
                                    icon: const Icon(Icons.delete_outline, size: 19, color: dangerRed),
                                  ),
                                Icon(Icons.open_in_new, color: colors.textMuted, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class FullscreenBarcodeScreen extends StatelessWidget {
  final String name;
  final String number;
  final Barcode barcode;
  final String data;
  final bool isQr;

  const FullscreenBarcodeScreen({
    super.key,
    required this.name,
    required this.number,
    required this.barcode,
    required this.data,
    required this.isQr,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF111827),
        elevation: 0,
        title: Text(name, style: const TextStyle(color: Color(0xFF111827), fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: Center(
          child: RotatedBox(
            quarterTurns: isQr ? 0 : 1,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BarcodeWidget(
                    barcode: barcode,
                    data: data,
                    width: isQr ? 290 : 420,
                    height: isQr ? 290 : 180,
                    drawText: false,
                    errorBuilder: (_, error) => Text(
                      'Code konnte nicht erzeugt werden:\n$error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: dangerRed),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    number,
                    style: const TextStyle(
                      color: Color(0xFF111827),
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CardDetailScreen extends StatefulWidget {
  final LoyaltyCard card;
  final VoidCallback onToggleFavorite;
  final ValueChanged<String> onBalanceChanged;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const CardDetailScreen({
    super.key,
    required this.card,
    required this.onToggleFavorite,
    required this.onBalanceChanged,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<CardDetailScreen> createState() => _CardDetailScreenState();
}

class _CardDetailScreenState extends State<CardDetailScreen> {
  // 0 = Code, 1 = Vorderseite, 2 = Rückseite
  late int _viewIndex;
  late bool _isFavorite;
  late String _balance;
  bool _showShareQr = false;

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.card.isFavorite;
    _balance = widget.card.balance;
    if (widget.card.number.isNotEmpty) {
      _viewIndex = 0;
    } else if (widget.card.hasFrontImage) {
      _viewIndex = 1;
    } else {
      _viewIndex = 2;
    }
    _enableKeepAwakeAndBrightness();
  }

  Future<void> _enableKeepAwakeAndBrightness() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
    if (kIsWeb) return;
    try {
      await ScreenBrightness.instance.setApplicationScreenBrightness(1.0);
    } catch (_) {}
  }

  @override
  void dispose() {
    WakelockPlus.disable().catchError((_) {});
    if (!kIsWeb) {
      ScreenBrightness.instance.resetApplicationScreenBrightness().catchError((_) {});
    }
    super.dispose();
  }

  Barcode _resolveBarcode() {
    if (widget.card.format == 'QR') return Barcode.qrCode();
    if (widget.card.format == 'EAN13') return Barcode.ean13();
    return Barcode.code128();
  }

  String _prepareData() {
    if (widget.card.format == 'EAN13') {
      final digits = widget.card.number.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 12) return digits.substring(0, 12);
    }
    return widget.card.number;
  }

  String _shareQrPayload() => jsonEncode({
        'app': 'KartenWallet',
        'name': widget.card.name,
        'number': widget.card.number,
        'format': widget.card.format,
        'category': widget.card.category,
        if (_balance.trim().isNotEmpty) 'balance': _balance.trim(),
      });

  void _shareSingleCard() {
    final c = widget.card;
    final parts = [
      'KartenWallet – ${c.name}',
      if (c.number.isNotEmpty) 'Nummer: ${c.number} (${c.format})',
      'Kategorie: ${c.category}',
      if (_balance.trim().isNotEmpty) 'Guthaben: ${_balance.trim()}',
      if (c.note.trim().isNotEmpty) 'Notiz: ${c.note.trim()}',
    ];
    Clipboard.setData(ClipboardData(text: parts.join('\n')));
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Kartendaten zum Teilen kopiert')),
    );
  }

  Future<void> _editBalanceDialog() async {
    final colors = AppColors.of(context);
    final ctrl = TextEditingController(text: _balance);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.bgSurface,
        title: const Text('Guthaben anpassen'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'z. B. 25,00 €',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(backgroundColor: accentBlue, foregroundColor: Colors.white),
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null) {
      setState(() => _balance = result);
      widget.onBalanceChanged(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final card = widget.card;
    final bannerColor = parseHex(card.colorHex);
    final fg = isDarkColor(bannerColor) ? Colors.white : const Color(0xFF111827);
    final frontBytes = decodeBase64Safe(card.imageBase64);
    final backBytes = decodeBase64Safe(card.backImageBase64);
    final hasCode = card.number.isNotEmpty;
    final expiryBadge = buildExpiryBadge(card.expiresAt, colors);

    final segments = <ButtonSegment<int>>[
      if (hasCode) const ButtonSegment(value: 0, icon: Icon(Icons.qr_code_2), label: Text('Code')),
      if (frontBytes != null) const ButtonSegment(value: 1, icon: Icon(Icons.image_outlined), label: Text('Vorne')),
      if (backBytes != null) const ButtonSegment(value: 2, icon: Icon(Icons.flip_to_back_outlined), label: Text('Hinten')),
    ];

    final activeBytes = _viewIndex == 1 ? frontBytes : (_viewIndex == 2 ? backBytes : null);
    final badgeLabel = _showShareQr
        ? 'TEILEN'
        : (_viewIndex == 0 ? card.format : (_viewIndex == 1 ? 'VORNE' : 'HINTEN'));

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(card.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            onPressed: _shareSingleCard,
            tooltip: 'Karte teilen (kopieren)',
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => _showShareQr = !_showShareQr);
            },
            tooltip: _showShareQr ? 'Zurück zur Karte' : 'Als QR-Code teilen',
            icon: Icon(
              _showShareQr ? Icons.credit_card_rounded : Icons.qr_code_2_rounded,
              color: _showShareQr ? accentBlue : colors.textPrimary,
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() => _isFavorite = !_isFavorite);
              widget.onToggleFavorite();
            },
            tooltip: _isFavorite ? 'Aus Favoriten entfernen' : 'Als Favorit markieren',
            icon: Icon(
              _isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
              color: _isFavorite ? favoriteGold : colors.textPrimary,
            ),
          ),
          IconButton(onPressed: widget.onEdit, icon: const Icon(Icons.edit_outlined), tooltip: 'Bearbeiten'),
          IconButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  backgroundColor: colors.bgSurface,
                  title: const Text('Karte löschen?'),
                  content: Text('„${card.name}“ wirklich löschen?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onDelete();
                      },
                      style: TextButton.styleFrom(foregroundColor: dangerRed),
                      child: const Text('Löschen'),
                    ),
                  ],
                ),
              );
            },
            icon: const Icon(Icons.delete_outline, color: dangerRed),
            tooltip: 'Löschen',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: bannerColor,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  BrandBadge(name: card.name, colorHex: card.colorHex, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(card.name, style: TextStyle(color: fg, fontSize: 22, fontWeight: FontWeight.bold)),
                        Text(
                          '${card.category}  •  ${card.usageCount}× genutzt',
                          style: TextStyle(color: fg.withValues(alpha: 0.85), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      badgeLabel,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            if (expiryBadge != null || _balance.trim().isNotEmpty || card.note.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: colors.bgSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ?expiryBadge,
                        InkWell(
                          onTap: _editBalanceDialog,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: successGreen.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: successGreen.withValues(alpha: 0.45)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _balance.trim().isEmpty
                                      ? 'Guthaben eintragen'
                                      : 'Guthaben: ${_balance.trim()}',
                                  style: const TextStyle(
                                    color: successGreen,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.edit, size: 12, color: successGreen),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (card.note.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.sticky_note_2_outlined, size: 16, color: colors.textMuted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              card.note.trim(),
                              style: TextStyle(color: colors.textPrimary, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (!_showShareQr && segments.length > 1) ...[
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  segments: segments,
                  selected: {_viewIndex},
                  onSelectionChanged: (s) => setState(() => _viewIndex = s.first),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: colors.borderSubtle.withValues(alpha: 0.5)),
                ),
                child: _showShareQr
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          BarcodeWidget(
                            barcode: Barcode.qrCode(),
                            data: _shareQrPayload(),
                            width: 230,
                            height: 230,
                            drawText: false,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Mit anderem Gerät scannen zum Teilen',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Color(0xFF111827), fontWeight: FontWeight.w600),
                          ),
                        ],
                      )
                    : activeBytes != null
                        ? InteractiveViewer(
                            maxScale: 4,
                            child: Center(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.memory(activeBytes, fit: BoxFit.contain),
                              ),
                            ),
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (hasCode)
                                BarcodeWidget(
                                  barcode: _resolveBarcode(),
                                  data: _prepareData(),
                                  width: card.format == 'QR' ? 230 : double.infinity,
                                  height: card.format == 'QR' ? 230 : 140,
                                  drawText: false,
                                  errorBuilder: (_, error) => Text(
                                    'Code konnte nicht erzeugt werden:\n$error',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: dangerRed),
                                  ),
                                ),
                              const SizedBox(height: 20),
                              Text(
                                card.number,
                                style: const TextStyle(
                                  color: Color(0xFF111827),
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(text: card.number));
                                      HapticFeedback.lightImpact();
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Kartennummer kopiert')),
                                      );
                                    },
                                    icon: const Icon(Icons.copy, size: 18, color: Color(0xFF111827)),
                                    label: const Text('Nummer kopieren', style: TextStyle(color: Color(0xFF111827))),
                                  ),
                                  if (hasCode)
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => FullscreenBarcodeScreen(
                                              name: card.name,
                                              number: card.number,
                                              barcode: _resolveBarcode(),
                                              data: _prepareData(),
                                              isQr: card.format == 'QR',
                                            ),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.screen_rotation_rounded, size: 18, color: Color(0xFF111827)),
                                      label: const Text('Groß / Querformat', style: TextStyle(color: Color(0xFF111827))),
                                    ),
                                ],
                              ),
                            ],
                          ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LiveScannerScreen extends StatefulWidget {
  const LiveScannerScreen({super.key});

  @override
  State<LiveScannerScreen> createState() => _LiveScannerScreenState();
}

class _LiveScannerScreenState extends State<LiveScannerScreen> {
  bool _handled = false;

  String _mapMobileScannerFormat(ms.BarcodeFormat format) {
    switch (format) {
      case ms.BarcodeFormat.qrCode:
        return 'QR';
      case ms.BarcodeFormat.ean13:
        return 'EAN13';
      default:
        return 'CODE128';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Karte live scannen'),
      ),
      body: Stack(
        children: [
          ms.MobileScanner(
            onDetect: (ms.BarcodeCapture capture) {
              if (_handled) return;
              for (final barcode in capture.barcodes) {
                final raw = barcode.rawValue?.trim();
                if (raw != null && raw.isNotEmpty) {
                  _handled = true;
                  HapticFeedback.mediumImpact();
                  Navigator.of(context).pop((raw, _mapMobileScannerFormat(barcode.format)));
                  return;
                }
              }
            },
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: Colors.black.withValues(alpha: 0.65),
              child: const Text(
                'Strichcode oder QR-Code ruhig vor die Kamera halten',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CardFormSheet extends StatefulWidget {
  final LoyaltyCard? existing;
  final String? initialName;
  final int nextId;

  const CardFormSheet({super.key, this.existing, this.initialName, required this.nextId});

  @override
  State<CardFormSheet> createState() => _CardFormSheetState();
}

class _CardFormSheetState extends State<CardFormSheet> {
  final ImagePicker _picker = ImagePicker();
  late TextEditingController _nameCtrl;
  late TextEditingController _numCtrl;
  late TextEditingController _noteCtrl;
  late TextEditingController _balanceCtrl;
  String _selectedPreset = '– Eigene Karte –';
  String _format = 'AUTO';
  String _colorHex = '#0050AA';
  String _category = 'Sonstiges';
  String _imageBase64 = '';
  String _backImageBase64 = '';
  DateTime? _expiresAt;
  bool _isScanning = false;
  bool _suppressAutoSuggest = false;
  bool _showExtras = false;
  List<String> _suggestions = [];
  String _detectHint = 'Nummer eingeben oder oben scannen';

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? widget.initialName ?? '');
    _numCtrl = TextEditingController(text: widget.existing?.number ?? '');
    _noteCtrl = TextEditingController(text: widget.existing?.note ?? '');
    _balanceCtrl = TextEditingController(text: widget.existing?.balance ?? '');
    _format = widget.existing?.format == 'IMAGE' ? 'AUTO' : (widget.existing?.format ?? 'AUTO');
    _colorHex = widget.existing?.colorHex ?? '#0050AA';
    _category = widget.existing?.category ?? 'Sonstiges';
    _imageBase64 = widget.existing?.imageBase64 ?? '';
    _backImageBase64 = widget.existing?.backImageBase64 ?? '';
    _expiresAt = widget.existing?.expiresAt;
    _showExtras = (widget.existing?.balance.trim().isNotEmpty ?? false) ||
        (widget.existing?.note.trim().isNotEmpty ?? false) ||
        widget.existing?.expiresAt != null;
    _nameCtrl.addListener(_onNameChanged);
    _numCtrl.addListener(_updateHint);
    _updateHint();
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onNameChanged);
    _nameCtrl.dispose();
    _numCtrl.dispose();
    _noteCtrl.dispose();
    _balanceCtrl.dispose();
    super.dispose();
  }

  void _onNameChanged() {
    if (_suppressAutoSuggest || !mounted) return;
    final query = _nameCtrl.text.trim().toLowerCase();
    if (query.isEmpty) {
      setState(() => _suggestions = []);
      return;
    }

    final exactKey = findExactPresetKey(query);
    final matches = cardPresets.keys
        .where((k) => k.toLowerCase().contains(query))
        .take(5)
        .toList();

    setState(() {
      _suggestions = exactKey != null && matches.length == 1 ? [] : matches;
      if (exactKey != null && widget.existing == null) {
        final preset = cardPresets[exactKey]!;
        _selectedPreset = exactKey;
        _colorHex = preset.colorHex;
        _format = preset.format;
        _category = inferCategoryForName(exactKey);
      }
    });
    if (exactKey != null && widget.existing == null) {
      _updateHint();
    }
  }

  void _applyPreset(String presetKey) {
    final preset = cardPresets[presetKey]!;
    _suppressAutoSuggest = true;
    setState(() {
      _selectedPreset = presetKey;
      _nameCtrl.text = presetKey;
      _nameCtrl.selection = TextSelection.collapsed(offset: presetKey.length);
      _colorHex = preset.colorHex;
      _format = preset.format;
      _category = inferCategoryForName(presetKey);
      _suggestions = [];
    });
    _suppressAutoSuggest = false;
    _updateHint();
  }

  void _updateHint() {
    if (!mounted) return;
    setState(() {
      if (_numCtrl.text.trim().isEmpty) {
        _detectHint = 'Nummer eingeben oder oben scannen';
      } else if (_format == 'AUTO') {
        _detectHint = detectBarcodeFormat(_numCtrl.text).$2;
      } else if (_format == 'EAN13') {
        _detectHint = 'Format: EAN-13 (12 oder 13 Ziffern)';
      } else if (_format == 'CODE128') {
        _detectHint = 'Format: Code 128 (flexibler Strichcode)';
      } else {
        _detectHint = 'Format: QR-Code';
      }
    });
  }

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final initial = _expiresAt ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(DateTime(2020)) ? now : initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2050),
    );
    if (picked != null) {
      setState(() => _expiresAt = picked);
    }
  }

  Future<void> _openLiveScanner() async {
    final result = await Navigator.of(context).push<(String, String)>(
      MaterialPageRoute(builder: (_) => const LiveScannerScreen()),
    );
    if (result == null || !mounted) return;
    setState(() {
      _numCtrl.text = result.$1;
      _format = result.$2;
    });
    _updateHint();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Code erkannt & eingetragen: ${result.$1}')),
    );
  }

  String _mapMlKitFormat(BarcodeFormat format) {
    switch (format) {
      case BarcodeFormat.qrCode:
        return 'QR';
      case BarcodeFormat.ean13:
        return 'EAN13';
      default:
        return 'CODE128';
    }
  }

  String? _extractCardNumberFromText(String text) {
    final regex = RegExp(r'(?:\d[\s-]*){8,20}');
    for (final match in regex.allMatches(text)) {
      final candidate = match.group(0)!.replaceAll(RegExp(r'[\s-]'), '');
      if (candidate.length >= 8 && candidate.length <= 20) {
        return candidate;
      }
    }
    return null;
  }

  Future<void> _scanImageAndFill(String filePath) async {
    if (kIsWeb) return;

    setState(() => _isScanning = true);
    final inputImage = InputImage.fromFilePath(filePath);
    final barcodeScanner = BarcodeScanner();
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final barcodes = await barcodeScanner.processImage(inputImage);
      for (final barcode in barcodes) {
        final raw = barcode.rawValue?.trim();
        if (raw != null && raw.isNotEmpty) {
          setState(() {
            _numCtrl.text = raw;
            _format = _mapMlKitFormat(barcode.format);
          });
          _updateHint();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Code erkannt & eingetragen: $raw')),
            );
          }
          return;
        }
      }

      final recognized = await textRecognizer.processImage(inputImage);
      final foundNumber = _extractCardNumberFromText(recognized.text);
      if (foundNumber != null) {
        setState(() {
          _numCtrl.text = foundNumber;
          _format = 'AUTO';
        });
        _updateHint();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Nummer per Text erkannt: $foundNumber')),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Keine Kartennummer erkannt – Bild wurde trotzdem angehängt.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erkennung fehlgeschlagen: $e')),
        );
      }
    } finally {
      await barcodeScanner.close();
      await textRecognizer.close();
      if (mounted) setState(() => _isScanning = false);
    }
  }

  Future<void> _pickImage(ImageSource source, {required bool isBack}) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 90,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        if (isBack) {
          _backImageBase64 = base64Encode(bytes);
        } else {
          _imageBase64 = base64Encode(bytes);
        }
      });
      if (!isBack || _numCtrl.text.trim().isEmpty) {
        await _scanImageAndFill(file.path);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bild konnte nicht geladen werden: $e')),
        );
      }
    }
  }

  Future<void> _showImageSourceSheet({required bool isBack}) async {
    final colors = AppColors.of(context);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: colors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined, color: accentBlue),
                title: const Text('Foto aufnehmen'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: accentBlue),
                title: const Text('Aus Galerie / Screenshot wählen'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source != null) {
      await _pickImage(source, isBack: isBack);
    }
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    final num = _numCtrl.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte einen Kartennamen eingeben.')),
      );
      return;
    }
    if (num.isEmpty && _imageBase64.isEmpty && _backImageBase64.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte Kartennummer eingeben oder ein Foto/Screenshot auswählen.')),
      );
      return;
    }

    HapticFeedback.mediumImpact();
    final finalFormat = num.isEmpty
        ? 'IMAGE'
        : (_format == 'AUTO' ? detectBarcodeFormat(num).$1 : _format);

    Navigator.of(context).pop(
      LoyaltyCard(
        id: widget.existing?.id ?? widget.nextId,
        name: name,
        number: num,
        format: finalFormat,
        colorHex: _colorHex,
        imageBase64: _imageBase64,
        backImageBase64: _backImageBase64,
        isFavorite: widget.existing?.isFavorite ?? false,
        lastUsedAt: widget.existing?.lastUsedAt,
        usageCount: widget.existing?.usageCount ?? 0,
        note: _noteCtrl.text.trim(),
        expiresAt: _expiresAt,
        category: _category,
        balance: _balanceCtrl.text.trim(),
      ),
    );
  }

  InputDecoration _modernDecoration(
    AppColors colors, {
    required String label,
    String? hint,
    IconData? icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: colors.textMuted, fontSize: 13),
      hintStyle: TextStyle(color: colors.textMuted.withValues(alpha: 0.65), fontSize: 13),
      prefixIcon: icon != null ? Icon(icon, size: 19, color: colors.textMuted) : null,
      filled: true,
      fillColor: colors.bgMain,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.borderSubtle.withValues(alpha: 0.45)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.borderSubtle.withValues(alpha: 0.45)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: accentBlue, width: 1.4),
      ),
    );
  }

  Widget _sectionCard(AppColors colors, {required List<Widget> children, String? title}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.bgElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderSubtle.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 10),
          ],
          ...children,
        ],
      ),
    );
  }

  Widget _buildImageTile(
    AppColors colors, {
    required String label,
    required Uint8List? bytes,
    required bool isBack,
    required VoidCallback onClear,
  }) {
    return Expanded(
      child: InkWell(
        onTap: _isScanning ? null : () => _showImageSourceSheet(isBack: isBack),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 82,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colors.bgMain,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: bytes != null ? accentBlue.withValues(alpha: 0.6) : colors.borderSubtle.withValues(alpha: 0.55),
            ),
          ),
          child: bytes != null
              ? Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(bytes, width: 52, height: 64, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: TextStyle(color: colors.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Tippen zum Ändern',
                            style: TextStyle(color: colors.textMuted, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: onClear,
                      icon: const Icon(Icons.close_rounded, size: 18, color: dangerRed),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Entfernen',
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isBack ? Icons.flip_to_back_outlined : Icons.add_photo_alternate_outlined,
                      color: colors.textMuted,
                      size: 22,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      label,
                      style: TextStyle(color: colors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      'Kamera / Galerie',
                      style: TextStyle(color: colors.textMuted, fontSize: 10),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final presetItems = ['– Eigene Karte –', ...cardPresets.keys];
    final previewFront = decodeBase64Safe(_imageBase64);
    final previewBack = decodeBase64Safe(_backImageBase64);
    final previewColor = parseHex(_colorHex);
    final previewFg = isDarkColor(previewColor) ? Colors.white : const Color(0xFF111827);
    final displayName = _nameCtrl.text.trim().isEmpty ? 'Neue Karte' : _nameCtrl.text.trim();
    final extrasCount = [
      _balanceCtrl.text.trim().isNotEmpty,
      _noteCtrl.text.trim().isNotEmpty,
      _expiresAt != null,
    ].where((e) => e).length;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: colors.borderSubtle,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing == null ? 'Neue Karte' : 'Karte bearbeiten',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: colors.textPrimary),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: colors.textMuted),
                    tooltip: 'Schließen',
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: previewColor,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          BrandBadge(name: displayName, colorHex: _colorHex, size: 46),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: previewFg, fontSize: 17, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  _category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: previewFg.withValues(alpha: 0.85), fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: _openLiveScanner,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.black.withValues(alpha: 0.28),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                            label: const Text('Scannen', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _sectionCard(
                      colors,
                      title: 'KARTE',
                      children: [
                        TextField(
                          controller: _nameCtrl,
                          decoration: _modernDecoration(
                            colors,
                            label: 'Kartenname',
                            hint: 'z. B. REWE, dm, Obi...',
                            icon: Icons.credit_card_outlined,
                          ),
                        ),
                        if (_suggestions.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: _suggestions.map((key) {
                              final preset = cardPresets[key]!;
                              return ActionChip(
                                avatar: BrandBadge(name: key, colorHex: preset.colorHex, size: 20),
                                label: Text(key, style: const TextStyle(fontSize: 12)),
                                backgroundColor: colors.bgMain,
                                side: BorderSide(color: parseHex(preset.colorHex).withValues(alpha: 0.65)),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _applyPreset(key),
                              );
                            }).toList(),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _selectedPreset,
                                isExpanded: true,
                                dropdownColor: colors.bgElevated,
                                decoration: _modernDecoration(colors, label: 'Vorlage'),
                                items: presetItems
                                    .map((p) => DropdownMenuItem(
                                          value: p,
                                          child: Text(p, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                                        ))
                                    .toList(),
                                onChanged: (val) {
                                  if (val == null) return;
                                  if (cardPresets.containsKey(val)) {
                                    _applyPreset(val);
                                  } else {
                                    setState(() => _selectedPreset = val);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: cardCategories.contains(_category) ? _category : 'Sonstiges',
                                isExpanded: true,
                                dropdownColor: colors.bgElevated,
                                decoration: _modernDecoration(colors, label: 'Kategorie'),
                                items: cardCategories
                                    .map((c) => DropdownMenuItem(
                                          value: c,
                                          child: Text(c, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                                        ))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => _category = val);
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _sectionCard(
                      colors,
                      title: 'CODE',
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: _numCtrl,
                                decoration: _modernDecoration(
                                  colors,
                                  label: 'Kartennummer',
                                  hint: 'Optional bei Foto',
                                  icon: Icons.numbers_rounded,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: DropdownButtonFormField<String>(
                                initialValue: _format,
                                isExpanded: true,
                                dropdownColor: colors.bgElevated,
                                decoration: _modernDecoration(colors, label: 'Format'),
                                items: const ['AUTO', 'EAN13', 'CODE128', 'QR']
                                    .map((f) => DropdownMenuItem(
                                          value: f,
                                          child: Text(f, style: const TextStyle(fontSize: 13)),
                                        ))
                                    .toList(),
                                onChanged: (val) {
                                  if (val == null) return;
                                  setState(() => _format = val);
                                  _updateHint();
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _detectHint,
                          style: TextStyle(
                            color: _numCtrl.text.trim().isEmpty ? colors.textMuted : colors.highlightBlue,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _sectionCard(
                      colors,
                      title: 'FOTOS (OPTIONAL)',
                      children: [
                        Row(
                          children: [
                            _buildImageTile(
                              colors,
                              label: 'Vorderseite',
                              bytes: previewFront,
                              isBack: false,
                              onClear: () => setState(() => _imageBase64 = ''),
                            ),
                            const SizedBox(width: 10),
                            _buildImageTile(
                              colors,
                              label: 'Rückseite',
                              bytes: previewBack,
                              isBack: true,
                              onClear: () => setState(() => _backImageBase64 = ''),
                            ),
                          ],
                        ),
                        if (_isScanning)
                          const Padding(
                            padding: EdgeInsets.only(top: 10),
                            child: LinearProgressIndicator(),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _sectionCard(
                      colors,
                      title: 'KARTENFARBE',
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: colorPalette.map((hex) {
                            final selected = _colorHex.toUpperCase() == hex.toUpperCase();
                            final c = parseHex(hex);
                            return GestureDetector(
                              onTap: () => setState(() => _colorHex = hex),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: c,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selected ? colors.textPrimary : Colors.transparent,
                                    width: 2.5,
                                  ),
                                ),
                                child: selected
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: isDarkColor(c) ? Colors.white : const Color(0xFF111827),
                                      )
                                    : null,
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: colors.bgElevated,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colors.borderSubtle.withValues(alpha: 0.45)),
                      ),
                      child: Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          initiallyExpanded: _showExtras,
                          onExpansionChanged: (v) => setState(() => _showExtras = v),
                          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                          leading: Icon(Icons.tune_rounded, size: 20, color: colors.textMuted),
                          title: Text(
                            extrasCount > 0
                                ? 'Weitere Details ($extrasCount aktiv)'
                                : 'Weitere Details (optional)',
                            style: TextStyle(color: colors.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            'Guthaben, Ablaufdatum, Notiz',
                            style: TextStyle(color: colors.textMuted, fontSize: 11.5),
                          ),
                          children: [
                            TextField(
                              controller: _balanceCtrl,
                              decoration: _modernDecoration(
                                colors,
                                label: 'Guthaben',
                                hint: 'z. B. 25,00 €',
                                icon: Icons.account_balance_wallet_outlined,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: _pickExpiryDate,
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                                      decoration: BoxDecoration(
                                        color: colors.bgMain,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: colors.borderSubtle.withValues(alpha: 0.45)),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(Icons.event_outlined, size: 19, color: colors.textMuted),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              _expiresAt == null
                                                  ? 'Ablaufdatum wählen'
                                                  : 'Gültig bis ${formatDateDe(_expiresAt!)}',
                                              style: TextStyle(
                                                color: _expiresAt == null ? colors.textMuted : colors.textPrimary,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (_expiresAt != null) ...[
                                  const SizedBox(width: 6),
                                  IconButton(
                                    onPressed: () => setState(() => _expiresAt = null),
                                    icon: const Icon(Icons.close_rounded, color: dangerRed, size: 20),
                                    tooltip: 'Ablaufdatum entfernen',
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _noteCtrl,
                              maxLines: 2,
                              minLines: 1,
                              decoration: _modernDecoration(
                                colors,
                                label: 'Notiz',
                                hint: 'z. B. PIN oder Kundennummer',
                                icon: Icons.sticky_note_2_outlined,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: BoxDecoration(
                color: colors.bgSurface,
                border: Border(top: BorderSide(color: colors.borderSubtle.withValues(alpha: 0.5))),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check_rounded, size: 20),
                  label: Text(
                    widget.existing == null ? 'Karte speichern' : 'Änderungen speichern',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accentBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}