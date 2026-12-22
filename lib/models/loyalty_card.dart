import '../data/brochures_data.dart';
import 'receipt_entry.dart';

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
  final String offerUrl;
  final List<ReceiptEntry> receipts;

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
    this.offerUrl = '',
    this.receipts = const [],
  });

  bool get hasImage => imageBase64.isNotEmpty || backImageBase64.isNotEmpty;
  bool get hasFrontImage => imageBase64.isNotEmpty;
  bool get hasBackImage => backImageBase64.isNotEmpty;
  bool get hasOfferUrl => offerUrl.trim().isNotEmpty;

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
    String? offerUrl,
    List<ReceiptEntry>? receipts,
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
      offerUrl: offerUrl ?? this.offerUrl,
      receipts: receipts ?? this.receipts,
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
    'offerUrl': offerUrl,
    if (receipts.isNotEmpty)
      'receipts': receipts.map((r) => r.toJson()).toList(),
  };

  factory LoyaltyCard.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] as String?)?.trim().isNotEmpty == true
        ? (json['name'] as String).trim()
        : 'Karte';
    final rawCat = json['category'] as String?;
    final rawUsage = json['usageCount'];
    final usageCount = rawUsage is int ? (rawUsage < 0 ? 0 : rawUsage) : 0;
    final rawReceipts = json['receipts'];
    final receipts = rawReceipts is List
        ? rawReceipts
              .whereType<Map>()
              .map(
                (m) => ReceiptEntry.fromJson(Map<String, dynamic>.from(m)),
              )
              .toList()
        : const <ReceiptEntry>[];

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
      usageCount: usageCount,
      note: (json['note'] as String?) ?? '',
      expiresAt: json['expiresAt'] is String
          ? DateTime.tryParse(json['expiresAt'] as String)
          : null,
      category: (rawCat != null && rawCat.trim().isNotEmpty)
          ? rawCat.trim()
          : inferCategoryForName(name),
      balance: (json['balance'] as String?) ?? '',
      offerUrl: (json['offerUrl'] as String?)?.trim() ?? '',
      receipts: receipts,
    );
  }
}