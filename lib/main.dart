import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';
import 'services/app_lock_controller.dart';
import 'theme/app_colors.dart';

void main() {
  runApp(const KartenWalletApp());
}

class KartenWalletApp extends StatefulWidget {
  final AppLockController? appLockController;

  const KartenWalletApp({super.key, this.appLockController});

  @override
  State<KartenWalletApp> createState() => _KartenWalletAppState();
}

class _KartenWalletAppState extends State<KartenWalletApp>
    with WidgetsBindingObserver {
  static const String _themeModeKey = 'kartenwallet_theme_mode_v1';
  ThemeMode _themeMode = ThemeMode.system;
  late final AppLockController _appLock;
  late final bool _ownsAppLock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsAppLock = widget.appLockController == null;
    _appLock = widget.appLockController ?? AppLockController();
    _loadThemeMode();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsAppLock) {
      _appLock.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appLock.handleLifecycleState(state);
  }

  Future<void> _loadThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_themeModeKey);
      if (!mounted) return;
      setState(() {
        _themeMode = switch (saved) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        };
      });
    } catch (_) {}
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
      await prefs.setString(_themeModeKey, value);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final darkTheme = ThemeData.dark().copyWith(
      scaffoldBackgroundColor: AppColors.dark.bgMain,
      colorScheme: const ColorScheme.dark(
        primary: accentBlue,
        surface: Color(0xFF161B22),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.dark.bgSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: AppColors.dark.textPrimary,
      ),
    );

    final lightTheme = ThemeData.light().copyWith(
      scaffoldBackgroundColor: AppColors.light.bgMain,
      colorScheme: const ColorScheme.light(
        primary: accentBlue,
        surface: Color(0xFFFFFFFF),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.light.bgSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: AppColors.light.textPrimary,
      ),
    );

    return MaterialApp(
      title: 'KartenWallet',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: _themeMode,
      builder: (context, child) {
        return ListenableBuilder(
          listenable: _appLock,
          builder: (context, _) {
            final cover = _appLock.shouldCoverScreen;
            return Stack(
              children: [
                if (child != null)
                  ExcludeSemantics(
                    excluding: cover,
                    child: AbsorbPointer(absorbing: cover, child: child),
                  ),
                if (cover)
                  Positioned.fill(
                    child: _GlobalAppLockOverlay(
                      isAuthenticating: _appLock.isAuthenticating,
                      onUnlock: _appLock.authenticate,
                    ),
                  ),
              ],
            );
          },
        );
      },
      home: HomeScreen(
        themeMode: _themeMode,
        onThemeModeChanged: _setThemeMode,
        appLock: _appLock,
      ),
    );
  }
}

class _GlobalAppLockOverlay extends StatelessWidget {
  final bool isAuthenticating;
  final VoidCallback onUnlock;

  const _GlobalAppLockOverlay({
    required this.isAuthenticating,
    required this.onUnlock,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return PopScope(
      canPop: false,
      child: FocusScope(
        autofocus: true,
        child: Scaffold(
          backgroundColor: colors.bgMain,
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 64,
                    color: accentBlue,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'KartenWallet ist gesperrt',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Entsperre die App mit Fingerabdruck, Gesichtserkennung oder Geräte-PIN.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textMuted, fontSize: 14),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: isAuthenticating ? null : onUnlock,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text(
                      'Entsperren',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
