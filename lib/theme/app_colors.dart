import 'package:material_ui/material_ui.dart';

const Color accentBlue = Color(0xFF2F81F7);
const Color dangerRed = Color(0xFFDA3633);
const Color favoriteGold = Color(0xFFE3B341);
const Color warningOrange = Color(0xFFF0883E);
const Color successGreen = Color(0xFF2EA043);

class AppColors {
  final Color bgMain;
  final Color bgSurface;
  final Color bgElevated;
  final Color borderSubtle;
  final Color textPrimary;
  final Color textMuted;
  final Color highlightBlue;

  const AppColors({
    required this.bgMain,
    required this.bgSurface,
    required this.bgElevated,
    required this.borderSubtle,
    required this.textPrimary,
    required this.textMuted,
    required this.highlightBlue,
  });

  static const AppColors dark = AppColors(
    bgMain: Color(0xFF0D1117),
    bgSurface: Color(0xFF161B22),
    bgElevated: Color(0xFF1C2128),
    borderSubtle: Color(0xFF30363D),
    textPrimary: Color(0xFFF0F6FC),
    textMuted: Color(0xFF8B949E),
    highlightBlue: Color(0xFF58A6FF),
  );

  static const AppColors light = AppColors(
    bgMain: Color(0xFFF4F6F9),
    bgSurface: Color(0xFFFFFFFF),
    bgElevated: Color(0xFFFFFFFF),
    borderSubtle: Color(0xFFD0D7DE),
    textPrimary: Color(0xFF1F2328),
    textMuted: Color(0xFF57606A),
    highlightBlue: Color(0xFF0969DA),
  );

  static AppColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}
