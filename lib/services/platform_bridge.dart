import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

class PlatformBridge {
  PlatformBridge._();

  static const MethodChannel _channel = MethodChannel(
    'de.steve.kartenwallet/platform',
  );

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool get isMobile => isAndroid || isIOS;

  /// Startet eine installierte Android-App direkt per PackageManager.
  static Future<bool> launchAndroidPackage(String packageName) async {
    if (!isAndroid || packageName.trim().isEmpty) return false;
    try {
      final launched = await _channel.invokeMethod<bool>('launchPackage', {
        'packageName': packageName.trim(),
      });
      return launched == true;
    } catch (_) {
      return false;
    }
  }

  /// Aktiviert oder deaktiviert Android FLAG_SECURE (verhindert Screenshots
  /// und sensible Inhalte in der Recent-Apps-Vorschau).
  static Future<void> setSecureFlag(bool enabled) async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setSecureFlag', {'enabled': enabled});
    } catch (_) {}
  }
}
