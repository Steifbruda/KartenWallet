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