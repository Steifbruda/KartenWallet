import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'barcode_utils.dart';

Widget? buildExpiryBadge(
  DateTime? expiresAt,
  AppColors colors, {
  bool compact = false,
}) {
  if (expiresAt == null) return null;
  final daysLeft = daysUntilExpiry(expiresAt);

  late final String text;
  late final Color color;
  if (daysLeft < 0) {
    text = 'Abgelaufen';
    color = dangerRed;
  } else if (daysLeft == 0) {
    text = 'Läuft heute ab';
    color = warningOrange;
  } else if (daysLeft == 1) {
    text = compact ? 'Morgen' : 'Läuft morgen ab';
    color = warningOrange;
  } else if (daysLeft <= 30) {
    text = compact ? 'Noch $daysLeft T.' : 'Läuft in $daysLeft Tagen ab';
    color = warningOrange;
  } else {
    if (compact) return null;
    text = 'Gültig bis ${formatDateDe(expiresAt)}';
    color = colors.textMuted;
  }

  return Container(
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 6 : 8,
      vertical: compact ? 2 : 4,
    ),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: color.withValues(alpha: 0.45)),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: compact ? 10 : 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
