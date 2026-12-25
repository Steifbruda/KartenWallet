import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'platform_bridge.dart';

class AppLockController extends ChangeNotifier {
  static const String appLockStorageKey = 'kartenwallet_app_lock_v1';

  final LocalAuthentication _localAuth;

  bool _enabled = false;
  bool _unlocked = true;
  bool _privacyShieldActive = false;
  bool _authenticating = false;
  bool _wentToBackground = false;
  int _suppressLockDepth = 0;
  final List<Timer> _releaseTimers = [];
  VoidCallback? _pendingAfterUnlock;

  AppLockController({LocalAuthentication? localAuth})
    : _localAuth = localAuth ?? LocalAuthentication();

  bool get enabled => _enabled;
  bool get isUnlocked => _unlocked;
  bool get isAuthenticating => _authenticating;
  bool get isLocked => _enabled && !_unlocked;
  bool get shouldCoverScreen =>
      _enabled && (!_unlocked || _privacyShieldActive);

  Future<bool> loadFromPrefs() async {
    if (kIsWeb) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLock = prefs.getBool(appLockStorageKey) ?? false;
      _enabled = savedLock;
      _unlocked = !savedLock;
      _privacyShieldActive = savedLock;
      notifyListeners();
      unawaited(PlatformBridge.setSecureFlag(savedLock));
      if (savedLock) {
        unawaited(authenticate());
      }
      return savedLock;
    } catch (_) {
      return false;
    }
  }

  void runAfterUnlock(VoidCallback action) {
    if (!isLocked) {
      action();
    } else {
      _pendingAfterUnlock = action;
    }
  }

  Future<T?> runWithoutAppLock<T>(Future<T> Function() action) async {
    _suppressLockDepth++;
    try {
      return await action();
    } finally {
      late final Timer timer;
      timer = Timer(const Duration(milliseconds: 600), () {
        _releaseTimers.remove(timer);
        if (_suppressLockDepth > 0) {
          _suppressLockDepth--;
        }
      });
      _releaseTimers.add(timer);
    }
  }

  void handleLifecycleState(AppLifecycleState state) {
    if (kIsWeb || !_enabled || _authenticating) return;

    if (state == AppLifecycleState.inactive) {
      if (_suppressLockDepth == 0 && !_privacyShieldActive) {
        _privacyShieldActive = true;
        notifyListeners();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_suppressLockDepth == 0) {
        _wentToBackground = true;
        _unlocked = false;
        _privacyShieldActive = true;
        notifyListeners();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_suppressLockDepth > 0) {
        _wentToBackground = false;
        if (_privacyShieldActive) {
          _privacyShieldActive = false;
          notifyListeners();
        }
        return;
      }

      if (_wentToBackground || !_unlocked) {
        _wentToBackground = false;
        _unlocked = false;
        _privacyShieldActive = true;
        notifyListeners();
        unawaited(authenticate());
      } else if (_privacyShieldActive) {
        _privacyShieldActive = false;
        notifyListeners();
      }
    }
  }

  Future<bool> authenticate() async {
    if (kIsWeb || _authenticating) return _unlocked;
    _authenticating = true;
    notifyListeners();
    try {
      final supported =
          await _localAuth.canCheckBiometrics ||
          await _localAuth.isDeviceSupported();
      if (!supported) {
        _unlocked = true;
        _privacyShieldActive = false;
        _flushPendingAfterUnlock();
        return true;
      }
      final ok = await _localAuth.authenticate(
        localizedReason:
            'Bitte authentifiziere dich, um KartenWallet zu entsperren',
      );
      _unlocked = ok;
      _privacyShieldActive = !ok;
      if (ok) {
        _flushPendingAfterUnlock();
      }
      return ok;
    } catch (_) {
      return false;
    } finally {
      _authenticating = false;
      notifyListeners();
    }
  }

  Future<({bool changed, String message})> toggleAppLock() async {
    if (kIsWeb) {
      return (
        changed: false,
        message: 'App-Lock ist in der Web-Version nicht verfügbar.',
      );
    }
    if (_authenticating) {
      return (changed: false, message: '');
    }

    _authenticating = true;
    notifyListeners();
    try {
      final supported =
          await _localAuth.canCheckBiometrics ||
          await _localAuth.isDeviceSupported();
      if (!supported) {
        return (
          changed: false,
          message:
              'Auf diesem Gerät ist keine Sperre (PIN/Biometrie) eingerichtet.',
        );
      }

      final ok = await _localAuth.authenticate(
        localizedReason: _enabled
            ? 'Bestätige zum Deaktivieren des App-Locks'
            : 'Bestätige zum Aktivieren des App-Locks',
      );
      if (!ok) {
        return (changed: false, message: '');
      }

      final next = !_enabled;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(appLockStorageKey, next);
      _enabled = next;
      _unlocked = true;
      _privacyShieldActive = false;
      _wentToBackground = false;
      unawaited(PlatformBridge.setSecureFlag(next));
      return (
        changed: true,
        message: next ? 'App-Lock aktiviert' : 'App-Lock deaktiviert',
      );
    } catch (_) {
      return (changed: false, message: 'Authentifizierung fehlgeschlagen.');
    } finally {
      _authenticating = false;
      notifyListeners();
    }
  }

  void _flushPendingAfterUnlock() {
    final action = _pendingAfterUnlock;
    _pendingAfterUnlock = null;
    if (action != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => action());
    }
  }

  @override
  void dispose() {
    for (final timer in _releaseTimers) {
      timer.cancel();
    }
    _releaseTimers.clear();
    super.dispose();
  }
}
