import 'dart:convert';

List<Map<String, dynamic>> jsonMapList(List<dynamic> source) {
  final result = <Map<String, dynamic>>[];
  for (final item in source) {
    if (item is Map<String, dynamic>) {
      result.add(item);
    } else if (item is Map) {
      result.add(Map<String, dynamic>.from(item));
    }
  }
  return result;
}

List<T> decodeJsonList<T>(
  String? raw,
  T Function(Map<String, dynamic> json) fromJson,
) {
  if (raw == null || raw.isEmpty) return <T>[];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List<dynamic>) return <T>[];
    return jsonMapList(decoded).map(fromJson).toList();
  } catch (_) {
    return <T>[];
  }
}
