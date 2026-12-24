import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/brand_matcher.dart';
import '../models/live_offer.dart';

class OffersFeedService {
  OffersFeedService._();
  static final OffersFeedService instance = OffersFeedService._();

  static const String feedUrl =
      'https://steifbruda.github.io/KartenWallet/offers.json';
  static const String _cacheKey = 'kartenwallet_live_offers_cache_v1';
  static const String _updatedKey = 'kartenwallet_live_offers_updated_v1';
  static const String _enabledKey = 'kartenwallet_live_offers_enabled_v1';

  List<LiveOffer> _offers = const [];
  DateTime? _lastSyncedAt;
  bool _enabled = true;

  List<LiveOffer> get offers => _enabled ? _offers : const [];
  DateTime? get lastSyncedAt => _lastSyncedAt;
  bool get enabled => _enabled;

  static List<LiveOffer> parseFeed(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return const [];
      final rawOffers = decoded['offers'];
      if (rawOffers is! List) return const [];
      return rawOffers
          .whereType<Map>()
          .map((m) => LiveOffer.fromJson(Map<String, dynamic>.from(m)))
          .where((o) => o.provider.isNotEmpty && o.title.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_enabledKey) ?? true;
      final cached = prefs.getString(_cacheKey);
      if (cached != null && cached.isNotEmpty) {
        _offers = parseFeed(cached);
      }
      final updatedRaw = prefs.getString(_updatedKey);
      if (updatedRaw != null) {
        _lastSyncedAt = DateTime.tryParse(updatedRaw);
      }
    } catch (_) {}
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, value);
  }

  Future<bool> refresh({http.Client? client}) async {
    if (!_enabled) return false;
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .get(Uri.parse(feedUrl))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return false;
      final decodedBody = utf8.decode(res.bodyBytes);
      final parsed = parseFeed(decodedBody);
      if (parsed.isEmpty) return false;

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
    if (!_enabled) return const [];
    return _offers
        .where(
          (o) =>
              matchBrandEntry(cardName, [MapEntry(o.provider, true)]) == true,
        )
        .toList();
  }
}
