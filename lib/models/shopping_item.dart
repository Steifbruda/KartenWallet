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