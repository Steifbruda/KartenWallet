import 'package:material_ui/material_ui.dart';

import '../data/card_presets.dart';
import '../theme/app_colors.dart';
import 'barcode_utils.dart';

class BrandBadge extends StatelessWidget {
  final String name;
  final String colorHex;
  final double size;

  const BrandBadge({
    super.key,
    required this.name,
    required this.colorHex,
    this.size = 46,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final logoPath = findBrandLogoAsset(name);
    final bg = parseHex(colorHex);
    final fg = isDarkColor(bg) ? Colors.white : const Color(0xFF111827);
    final label = getShortLabel(name);
    final fontSize = label.length <= 2
        ? size * 0.36
        : (label.length == 3 ? size * 0.27 : size * 0.22);

    Widget fallbackBadge() => Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(
          color: colors.borderSubtle.withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w800,
          fontSize: fontSize,
        ),
      ),
    );

    if (logoPath == null) {
      return fallbackBadge();
    }

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.1),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(
          color: colors.borderSubtle.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.18),
        child: Image.asset(
          logoPath,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => fallbackBadge(),
        ),
      ),
    );
  }
}
