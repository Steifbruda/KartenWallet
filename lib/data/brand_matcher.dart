String normalizeBrandKey(String input) => input
    .toLowerCase()
    .replaceAll('ä', 'ae')
    .replaceAll('ö', 'oe')
    .replaceAll('ü', 'ue')
    .replaceAll('ß', 'ss')
    .replaceAll(RegExp(r'[^a-z0-9]+'), '');

List<String> tokenizeBrandName(String input) => input
    .toLowerCase()
    .replaceAll('ä', 'ae')
    .replaceAll('ö', 'oe')
    .replaceAll('ü', 'ue')
    .replaceAll('ß', 'ss')
    .split(RegExp(r'[^a-z0-9]+'))
    .where((t) => t.isNotEmpty)
    .toList();

/// Findet den besten passenden Eintrag für [input] aus [entries] ohne
/// Fehlerkennungen bei kurzen Schlüsseln (z. B. "dm" in "Landmarkt",
/// "obi" in "Mobilcom", "norma" in "Normal" oder "new" in "New Yorker").
T? matchBrandEntry<T>(String input, Iterable<MapEntry<String, T>> entries) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return null;

  final lowerInput = trimmed.toLowerCase();
  final normInput = normalizeBrandKey(trimmed);
  if (normInput.isEmpty) return null;

  // 1. Exakte Übereinstimmung (case-insensitiv oder normalisiert)
  for (final entry in entries) {
    if (entry.key.toLowerCase() == lowerInput ||
        normalizeBrandKey(entry.key) == normInput) {
      return entry.value;
    }
  }

  final inputTokens = tokenizeBrandName(trimmed);
  if (inputTokens.isEmpty) return null;

  // 2. Wort-/Token-Treffer (längster Schlüssel gewinnt)
  T? bestTokenMatch;
  var bestTokenScore = 0;

  for (final entry in entries) {
    final keyTokens = tokenizeBrandName(entry.key);
    if (keyTokens.isEmpty) continue;

    // Alle Tokens des Schlüssels tauchen als ganze Wörter im Eingabenamen auf
    // (z. B. "dm Drogerie" -> "dm", "REWE Karte" -> "REWE", "OBI Baumarkt" -> "OBI").
    final keyInInput = _containsTokenSequence(inputTokens, keyTokens);
    // Oder die Eingabe entspricht den führenden ganzen Wörtern des Schlüssels
    // (z. B. "IKEA" -> "IKEA Family", "Shell" -> "Shell ClubSmart", "Lidl" -> "Lidl Plus").
    // Ab >= 4 Zeichen, damit generische 3-Buchstaben-Wörter wie "New" nicht treffen.
    final inputPrefixOfKey =
        inputTokens.length < keyTokens.length &&
        _startsWithTokens(keyTokens, inputTokens) &&
        normInput.length >= 4;

    if (keyInInput || inputPrefixOfKey) {
      final score =
          (keyInInput ? 1000 : 500) + normalizeBrandKey(entry.key).length;
      if (score > bestTokenScore) {
        bestTokenScore = score;
        bestTokenMatch = entry.value;
      }
    }
  }

  if (bestTokenMatch != null) return bestTokenMatch;

  // 3. Zusammengesetzte Wörter am Anfang (z. B. "PaybackKarte", "ReweBonus"):
  // Schlüssel >= 4 Zeichen und mindestens 3 Zeichen Anhang, damit normale Wörter
  // wie "Normal" (norma + l) oder "Elektroroller" nicht fälschlich treffen.
  if (normInput.length < 7) return null;

  T? bestCompoundMatch;
  var bestCompoundScore = 0;

  for (final entry in entries) {
    final normKey = normalizeBrandKey(entry.key);
    if (normKey.length < 4) continue;

    if (normInput.startsWith(normKey) &&
        normInput.length - normKey.length >= 3) {
      if (normKey.length > bestCompoundScore) {
        bestCompoundScore = normKey.length;
        bestCompoundMatch = entry.value;
      }
    }
  }

  return bestCompoundMatch;
}

bool _containsTokenSequence(List<String> haystack, List<String> needle) {
  if (needle.isEmpty || needle.length > haystack.length) return false;
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var allMatch = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        allMatch = false;
        break;
      }
    }
    if (allMatch) return true;
  }
  return false;
}

bool _startsWithTokens(List<String> full, List<String> prefix) {
  if (prefix.isEmpty || prefix.length > full.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (full[i] != prefix[i]) return false;
  }
  return true;
}
