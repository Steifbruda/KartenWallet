class ReceiptEntry {
  static int _fallbackCounter = 0;

  final String id;
  final String title;
  final DateTime date;
  final String amount;
  final String imageRef;

  const ReceiptEntry({
    required this.id,
    required this.title,
    required this.date,
    this.amount = '',
    this.imageRef = '',
  });

  static String generateId() =>
      'r_${DateTime.now().microsecondsSinceEpoch}_${++_fallbackCounter}';

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'date': date.toIso8601String(),
    'amount': amount,
    'imageRef': imageRef,
  };

  factory ReceiptEntry.fromJson(Map<String, dynamic> json) {
    return ReceiptEntry(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : generateId(),
      title: (json['title'] as String?)?.trim().isNotEmpty == true
          ? (json['title'] as String).trim()
          : 'Kassenbon',
      date: json['date'] is String
          ? (DateTime.tryParse(json['date'] as String) ?? DateTime.now())
          : DateTime.now(),
      amount: (json['amount'] as String?)?.trim() ?? '',
      imageRef: (json['imageRef'] as String?)?.trim() ?? '',
    );
  }
}
