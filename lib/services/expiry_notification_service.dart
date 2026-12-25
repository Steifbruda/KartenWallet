import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../data/provider_benefits_data.dart';
import '../models/loyalty_card.dart';

class ExpiryNotificationService {
  ExpiryNotificationService._();
  static final ExpiryNotificationService instance =
      ExpiryNotificationService._();

  static const String _channelId = 'kartenwallet_expiry_reminders';
  static const String _channelName = 'Ablauf-Erinnerungen';
  static const String _channelDesc =
      'Erinnert rechtzeitig vor Ablauf von Gutscheinen und Kundenkarten.';

  static const Map<String, String> _knownTimeZoneAliases = {
    'CET': 'Europe/Berlin',
    'CEST': 'Europe/Berlin',
    'MEZ': 'Europe/Berlin',
    'MESZ': 'Europe/Berlin',
    'W. Europe Standard Time': 'Europe/Berlin',
    'Central European Standard Time': 'Europe/Berlin',
    'Central European Summer Time': 'Europe/Berlin',
    'Mitteleuropäische Zeit': 'Europe/Berlin',
    'Mitteleuropäische Sommerzeit': 'Europe/Berlin',
    'GMT': 'Europe/London',
    'BST': 'Europe/London',
    'GMT Standard Time': 'Europe/London',
    'UTC': 'UTC',
    'EST': 'America/New_York',
    'EDT': 'America/New_York',
    'Eastern Standard Time': 'America/New_York',
    'PST': 'America/Los_Angeles',
    'PDT': 'America/Los_Angeles',
    'Pacific Standard Time': 'America/Los_Angeles',
    'JST': 'Asia/Tokyo',
    'Tokyo Standard Time': 'Asia/Tokyo',
  };

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _permissionRequested = false;
  Future<void>? _initFuture;
  Future<void> _syncQueue = Future<void>.value();
  String? _lastScheduledSignature;

  @visibleForTesting
  static String resolveLocalTimeZoneName({
    required String timeZoneName,
    required Duration timeZoneOffset,
    DateTime? referenceTime,
    Duration? oppositeSeasonOffset,
  }) {
    final locations = tz.timeZoneDatabase.locations;
    if (locations.isEmpty) return 'UTC';

    final trimmed = timeZoneName.trim();
    final alias = _knownTimeZoneAliases[trimmed];
    if (alias != null && locations.containsKey(alias)) {
      return alias;
    }

    if (locations.containsKey(trimmed)) {
      return trimmed;
    }

    final ref = referenceTime ?? DateTime.now();
    final refMs = ref.millisecondsSinceEpoch;
    final oppositeRef = DateTime(ref.year, ref.month + 6, ref.day);
    final oppositeMs = oppositeRef.millisecondsSinceEpoch;
    final expectedOppositeOffset =
        oppositeSeasonOffset ?? oppositeRef.timeZoneOffset;

    bool matchesBothSeasons(tz.Location loc) =>
        loc.timeZone(refMs).offset == timeZoneOffset &&
        loc.timeZone(oppositeMs).offset == expectedOppositeOffset;

    // 1. Bevorzugte Standard-Zonen mit DST-Abgleich (Sommer-/Winterzeit)
    for (final preferred in const [
      'Europe/Berlin',
      'Europe/Vienna',
      'Europe/Zurich',
      'Europe/London',
      'America/New_York',
      'America/Los_Angeles',
      'Asia/Tokyo',
      'UTC',
    ]) {
      final loc = locations[preferred];
      if (loc != null && matchesBothSeasons(loc)) {
        return preferred;
      }
    }

    // 2. Beliebige IANA-Zone mit identischem Offset in beiden Jahreshälften
    for (final entry in locations.entries) {
      if (matchesBothSeasons(entry.value)) {
        return entry.key;
      }
    }

    // 3. Fallback: nur aktueller Offset
    for (final entry in locations.entries) {
      if (entry.value.timeZone(refMs).offset == timeZoneOffset) {
        return entry.key;
      }
    }

    return 'UTC';
  }

  void _configureLocalTimeZone() {
    tz.initializeTimeZones();
    final now = DateTime.now();
    final name = resolveLocalTimeZoneName(
      timeZoneName: now.timeZoneName,
      timeZoneOffset: now.timeZoneOffset,
      referenceTime: now,
    );
    tz.setLocalLocation(tz.getLocation(name));
  }

  Future<void> ensureInitialized({bool requestPermission = false}) async {
    if (kIsWeb) return;
    if (!_initialized) {
      _initFuture ??= _doInitialize();
      await _initFuture;
    }
    if (_initialized && requestPermission && !_permissionRequested) {
      _permissionRequested = true;
      try {
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      } catch (_) {}
    }
  }

  Future<void> _doInitialize() async {
    try {
      _configureLocalTimeZone();
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: false,
        requestSoundPermission: true,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );
      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (_) {
      _initFuture = null;
    }
  }

  @visibleForTesting
  static List<({int id, String body, DateTime scheduledLocal, int daysBefore})>
  computeReminders(List<LoyaltyCard> cards, DateTime nowLocal) {
    final result =
        <({int id, String body, DateTime scheduledLocal, int daysBefore})>[];

    for (final card in cards) {
      final exp = card.expiresAt;
      if (exp == null) continue;

      // Bereits auf 0,00 € verbrauchte Gutscheine nicht mehr erinnern.
      if (card.balance.trim().isNotEmpty) {
        final parsedBal = parseEuroAmount(card.balance);
        if (parsedBal != null && parsedBal <= 0) continue;
      }

      final balanceSuffix = card.balance.trim().isNotEmpty
          ? ' (${card.balance.trim()})'
          : '';

      for (final daysBefore in const [14, 3, 1, 0]) {
        final targetDay = exp.subtract(Duration(days: daysBefore));
        final scheduled = DateTime(
          targetDay.year,
          targetDay.month,
          targetDay.day,
          10,
        );
        if (!scheduled.isAfter(nowLocal)) continue;

        final id = (card.id.abs() * 100 + daysBefore) & 0x7fffffff;
        final body = switch (daysBefore) {
          0 => '„${card.name}“$balanceSuffix läuft heute ab.',
          1 => '„${card.name}“$balanceSuffix läuft morgen ab.',
          _ => '„${card.name}“$balanceSuffix läuft in $daysBefore Tagen ab.',
        };
        result.add((
          id: id,
          body: body,
          scheduledLocal: scheduled,
          daysBefore: daysBefore,
        ));
      }
    }

    return result;
  }

  String _signatureFor(
    List<({int id, String body, DateTime scheduledLocal, int daysBefore})>
    reminders,
  ) {
    final parts =
        reminders
            .map(
              (r) => '${r.id}|${r.scheduledLocal.toIso8601String()}|${r.body}',
            )
            .toList()
          ..sort();
    return parts.join(';');
  }

  Future<void> syncCardExpiryReminders(List<LoyaltyCard> cards) {
    if (kIsWeb) return Future<void>.value();
    final snapshot = List<LoyaltyCard>.unmodifiable(cards);
    _syncQueue = _syncQueue.then((_) => _syncSerialized(snapshot));
    return _syncQueue;
  }

  Future<void> _syncSerialized(List<LoyaltyCard> cards) async {
    try {
      final reminders = computeReminders(cards, DateTime.now());
      final signature = _signatureFor(reminders);
      if (signature == _lastScheduledSignature) {
        return;
      }

      // Keine Berechtigung abfragen und nichts initialisieren, wenn gar keine
      // Ablauf-Erinnerungen anstehen und noch nichts geplant wurde.
      if (reminders.isEmpty && !_initialized) {
        _lastScheduledSignature = signature;
        return;
      }

      await ensureInitialized(requestPermission: reminders.isNotEmpty);
      if (!_initialized) return;

      await _plugin.cancelAll();
      if (reminders.isEmpty) {
        _lastScheduledSignature = signature;
        return;
      }

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      );

      for (final reminder in reminders) {
        final scheduled = tz.TZDateTime(
          tz.local,
          reminder.scheduledLocal.year,
          reminder.scheduledLocal.month,
          reminder.scheduledLocal.day,
          reminder.scheduledLocal.hour,
        );
        await _plugin.zonedSchedule(
          id: reminder.id,
          title: 'Gutschein / Karte läuft bald ab',
          body: reminder.body,
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      _lastScheduledSignature = signature;
    } catch (_) {}
  }
}
