import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';
import 'theme/app_colors.dart';

void main() {
  runApp(const KartenWalletApp());
}

class KartenWalletApp extends StatefulWidget {
  const KartenWalletApp({super.key});

  @override
  State<KartenWalletApp> createState() => _KartenWalletAppState();
}

class _KartenWalletAppState extends State<KartenWalletApp> {
  static const String _themeModeKey = 'kartenwallet_theme_mode_v1';
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _loadThemeMode();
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
      home: HomeScreen(
        themeMode: _themeMode,
        onThemeModeChanged: _setThemeMode,
      ),
    );
  }
}
