import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/card_presets.dart';
import '../theme/app_colors.dart';

const List<String> selectableBarcodeFormats = [
  'AUTO',
  'EAN13',
  'EAN8',
  'UPCA',
  'CODE128',
  'QR',
  'AZTEC',
  'DATAMATRIX',
  'PDF417',
];

bool isSquare2dBarcodeFormat(String format) =>
    format == 'QR' || format == 'AZTEC' || format == 'DATAMATRIX';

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

Color parseHex(String hex) {
  final clean = hex.replaceAll('#', '').trim();
  if (clean.length == 6 && RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean)) {
    final parsed = int.tryParse('FF$clean', radix: 16);
    if (parsed != null) return Color(parsed);
  }
  return accentBlue;
}

bool isDarkColor(Color c) {
  final brightness =
      (c.r * 255 * 299 + c.g * 255 * 587 + c.b * 255 * 114) / 1000;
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

bool isValidEan8Checksum(String digits8) {
  if (digits8.length != 8 || !RegExp(r'^\d{8}$').hasMatch(digits8)) {
    return false;
  }
  int total = 0;
  for (int i = 0; i < 7; i++) {
    final d = int.parse(digits8[i]);
    total += d * (i % 2 == 0 ? 3 : 1);
  }
  final check = (10 - (total % 10)) % 10;
  return check == int.parse(digits8[7]);
}

(String, String) detectBarcodeFormat(String input) {
  final cleaned = input.trim();
  if (cleaned.isEmpty) {
    return ('CODE128', 'Nummer eingeben oder oben scannen');
  }
  if (RegExp(r'^\d+$').hasMatch(cleaned)) {
    if (cleaned.length == 12) {
      return (
        'EAN13',
        'Erkannt: EAN-13 (12 Ziffern – 13. Prüfziffer wird automatisch ergänzt)',
      );
    }
    if (cleaned.length == 13) {
      if (isValidEan13Checksum(cleaned)) {
        return (
          'EAN13',
          'Erkannt: EAN-13 (13 Ziffern mit gültiger Prüfziffer)',
        );
      }
      return (
        'CODE128',
        'Erkannt: Code 128 (13 Ziffern, aber keine gültige EAN-13-Prüfziffer)',
      );
    }
  }
  return (
    'CODE128',
    'Erkannt: Code 128 (flexibler Strichcode für Buchstaben oder beliebige Länge)',
  );
}

/// Gruppiert lange Kartennummern rein optisch für die Anzeige (ohne Rohdaten zu verändern).
String formatCardNumberForDisplay(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.contains('://') || trimmed.startsWith('{')) return trimmed;

  final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
  if (compact.length < 9 || !RegExp(r'^[A-Za-z0-9-]+$').hasMatch(compact)) {
    return trimmed;
  }

  final buf = StringBuffer();
  for (int i = 0; i < compact.length; i++) {
    if (i > 0 && i % 4 == 0) buf.write(' ');
    buf.write(compact[i]);
  }
  return buf.toString();
}

String getShortLabel(String name) {
  if (brandShort.containsKey(name)) return brandShort[name]!;
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.length >= 2) return (words[0][0] + words[1][0]).toUpperCase();
  if (words.isNotEmpty) {
    return words[0].substring(0, words[0].length >= 2 ? 2 : 1).toUpperCase();
  }
  return '?';
}

Uint8List? decodeBase64Safe(String base64Str) {
  final trimmed = base64Str.trim();
  if (trimmed.isEmpty || trimmed.startsWith('card_img:')) return null;
  final cleaned = trimmed.contains(',')
      ? trimmed.split(',').last.trim()
      : trimmed;
  if (cleaned.isEmpty) return null;
  try {
    return base64Decode(cleaned);
  } catch (_) {
    return null;
  }
}
