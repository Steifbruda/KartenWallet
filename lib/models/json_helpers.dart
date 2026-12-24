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
  if (raw == null || raw.trim().isEmpty) return <T>[];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List<dynamic>) return <T>[];

    final result = <T>[];
    for (final map in jsonMapList(decoded)) {
      try {
        result.add(fromJson(map));
      } catch (_) {
        // Defekten Einzel-Eintrag ueberspringen, statt das Backup zu verlieren.
      }
    }
    return result;
  } catch (_) {
    return <T>[];
  }
}
