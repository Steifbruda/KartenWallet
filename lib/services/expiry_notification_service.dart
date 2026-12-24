import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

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
    'UTC': 'UTC',
  };

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  @visibleForTesting
  static String resolveLocalTimeZoneName({
    required String timeZoneName,
    required Duration timeZoneOffset,
    DateTime? referenceTime,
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

    final refMs = (referenceTime ?? DateTime.now()).millisecondsSinceEpoch;

    // Bevorzugte Standard-Zonen (z. B. Europe/Berlin für DACH)
    for (final preferred in const [
      'Europe/Berlin',
      'Europe/Vienna',
      'Europe/Zurich',
      'Europe/London',
      'America/New_York',
      'UTC',
    ]) {
      final loc = locations[preferred];
      if (loc != null && loc.timeZone(refMs).offset == timeZoneOffset) {
        return preferred;
      }
    }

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

  Future<void> ensureInitialized() async {
    if (kIsWeb || _initialized) return;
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
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      _initialized = true;
    } catch (_) {}
  }

  Future<void> syncCardExpiryReminders(List<LoyaltyCard> cards) async {
    if (kIsWeb) return;
    try {
      await ensureInitialized();
      if (!_initialized) return;

      await _plugin.cancelAll();
      final now = tz.TZDateTime.now(tz.local);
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

      for (final card in cards) {
        final exp = card.expiresAt;
        if (exp == null) continue;

        final balanceSuffix = card.balance.trim().isNotEmpty
            ? ' (${card.balance.trim()})'
            : '';

        for (final daysBefore in const [14, 3]) {
          final targetDay = exp.subtract(Duration(days: daysBefore));
          final scheduled = tz.TZDateTime(
            tz.local,
            targetDay.year,
            targetDay.month,
            targetDay.day,
            10,
          );
          if (!scheduled.isAfter(now)) continue;

          final id = (card.id.abs() * 100 + daysBefore) & 0x7fffffff;
          await _plugin.zonedSchedule(
            id: id,
            title: 'Gutschein / Karte läuft bald ab',
            body: '„${card.name}“$balanceSuffix läuft in $daysBefore Tagen ab.',
            scheduledDate: scheduled,
            notificationDetails: details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
        }
      }
    } catch (_) {}
  }
}
