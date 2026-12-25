import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/backup_validator.dart';
import '../data/brand_matcher.dart';
import '../data/brochures_data.dart';
import '../models/live_offer.dart';

class OffersFeedService {
  OffersFeedService._();
  static final OffersFeedService instance = OffersFeedService._();

  static const String feedUrl =
      'https://steifbruda.github.io/KartenWallet/offers.json';
  static const String _cacheKey = 'kartenwallet_live_offers_cache_v1';
  static const String _updatedKey = 'kartenwallet_live_offers_updated_v1';
  static const String _enabledKey = 'kartenwallet_live_offers_enabled_v1';
  static const Duration _autoRefreshInterval = Duration(hours: 6);

  List<LiveOffer> _offers = const [];
  DateTime? _lastSyncedAt;
  bool _enabled = true;

  List<LiveOffer> get offers => _enabled ? _offers : const [];
  DateTime? get lastSyncedAt => _lastSyncedAt;
  bool get enabled => _enabled;

  @visibleForTesting
  void resetForTesting({
    List<LiveOffer> offers = const [],
    DateTime? lastSyncedAt,
    bool enabled = true,
  }) {
    _offers = offers;
    _lastSyncedAt = lastSyncedAt;
    _enabled = enabled;
  }

  static bool _isNotExpired(LiveOffer offer, {DateTime? now}) {
    final raw = offer.validUntil.trim();
    if (raw.isEmpty) return true;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return true;
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final validDay = DateTime(parsed.year, parsed.month, parsed.day);
    return !validDay.isBefore(today);
  }

  static List<LiveOffer>? _parseFeedStrict(String rawJson, {DateTime? now}) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;
      final rawOffers = decoded['offers'];
      if (rawOffers is! List) return null;
      return rawOffers
          .whereType<Map>()
          .map((m) => LiveOffer.fromJson(Map<String, dynamic>.from(m)))
          .where((o) => o.provider.isNotEmpty && o.title.isNotEmpty)
          .where((o) => _isNotExpired(o, now: now))
          .map((o) {
            if (o.url.isEmpty) return o;
            final safeUri = BackupValidator.parseSafeBrochureUri(o.url);
            return LiveOffer(
              provider: o.provider,
              title: o.title,
              description: o.description,
              url: safeUri?.toString() ?? '',
              validUntil: o.validUntil,
            );
          })
          .toList();
    } catch (_) {
      return null;
    }
  }

  static List<LiveOffer> parseFeed(String rawJson, {DateTime? now}) {
    return _parseFeedStrict(rawJson, now: now) ?? const [];
  }

  Future<void> loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_enabledKey) ?? true;
      if (!_enabled) {
        _offers = const [];
        _lastSyncedAt = null;
        return;
      }
      final cached = prefs.getString(_cacheKey);
      if (cached != null && cached.isNotEmpty) {
        _offers = parseFeed(cached);
      } else {
        _offers = const [];
      }
      final updatedRaw = prefs.getString(_updatedKey);
      _lastSyncedAt = updatedRaw != null ? DateTime.tryParse(updatedRaw) : null;
    } catch (_) {}
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, value);
    if (!value) {
      _offers = const [];
      _lastSyncedAt = null;
      await prefs.remove(_cacheKey);
      await prefs.remove(_updatedKey);
    }
  }

  Future<bool> refresh({http.Client? client, bool force = false}) async {
    if (!_enabled) return false;
    if (!force &&
        _lastSyncedAt != null &&
        DateTime.now().difference(_lastSyncedAt!) < _autoRefreshInterval) {
      return false;
    }

    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .get(Uri.parse(feedUrl))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return false;
      final decodedBody = utf8.decode(res.bodyBytes);
      final parsed = _parseFeedStrict(decodedBody);
      if (parsed == null) return false;

      _offers = parsed;
      _lastSyncedAt = DateTime.now();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, decodedBody);
      await prefs.setString(_updatedKey, _lastSyncedAt!.toIso8601String());
      return true;
    } catch (_) {
      return false;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  List<LiveOffer> offersForCard(String cardName) {
    if (!_enabled || _offers.isEmpty) return const [];

    // Bekannte Marken mit einbeziehen, damit spezifischere Namen
    // (z. B. "Netto mit dem Scottie") nicht fälschlich an "Netto" fallen.
    final knownBrandMap = <String, String>{
      for (final b in brochuresList) b.name: normalizeBrandKey(b.name),
      for (final o in _offers) o.provider: normalizeBrandKey(o.provider),
    };
    final matchedBrandKey = matchBrandEntry(cardName, knownBrandMap.entries);
    if (matchedBrandKey == null) return const [];

    return _offers
        .where((o) => normalizeBrandKey(o.provider) == matchedBrandKey)
        .toList();
  }
}
