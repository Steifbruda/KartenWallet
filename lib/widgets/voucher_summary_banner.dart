import 'package:material_ui/material_ui.dart';

import '../data/provider_benefits_data.dart';
import '../models/loyalty_card.dart';
import '../theme/app_colors.dart';
import '../widgets/barcode_utils.dart';

class VoucherSummaryBanner extends StatelessWidget {
  final List<LoyaltyCard> cards;
  final String activeFilter;
  final ValueChanged<String> onSelectFilter;

  const VoucherSummaryBanner({
    super.key,
    required this.cards,
    required this.activeFilter,
    required this.onSelectFilter,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    var totalBalance = 0.0;
    var balanceCardCount = 0;
    var expiringSoonCount = 0;

    for (final c in cards) {
      final parsed = parseEuroAmount(c.balance);
      if (parsed != null && parsed > 0) {
        totalBalance += parsed;
        balanceCardCount++;
      }
      if (c.expiresAt != null) {
        final d = daysUntilExpiry(c.expiresAt!);
        if (d >= 0 && d <= 30) {
          expiringSoonCount++;
        }
      }
    }

    if (balanceCardCount == 0 && expiringSoonCount == 0) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.bgSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colors.borderSubtle.withValues(alpha: 0.85),
          ),
        ),
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (balanceCardCount > 0)
              ActionChip(
                avatar: const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 16,
                  color: successGreen,
                ),
                label: Text(
                  'Guthaben: ${formatEuroAmount(totalBalance)} ($balanceCardCount)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: activeFilter == 'Gutscheine'
                        ? successGreen
                        : colors.textPrimary,
                  ),
                ),
                backgroundColor: activeFilter == 'Gutscheine'
                    ? successGreen.withValues(alpha: 0.16)
                    : colors.bgSurface,
                side: BorderSide(
                  color: activeFilter == 'Gutscheine'
                      ? successGreen
                      : successGreen.withValues(alpha: 0.4),
                ),
                onPressed: () => onSelectFilter(
                  activeFilter == 'Gutscheine' ? 'Alle' : 'Gutscheine',
                ),
              ),
            if (expiringSoonCount > 0)
              ActionChip(
                avatar: const Icon(
                  Icons.schedule_outlined,
                  size: 16,
                  color: warningOrange,
                ),
                label: Text(
                  expiringSoonCount == 1
                      ? '1 läuft bald ab'
                      : '$expiringSoonCount laufen bald ab',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: activeFilter == 'Läuft bald ab'
                        ? warningOrange
                        : colors.textPrimary,
                  ),
                ),
                backgroundColor: activeFilter == 'Läuft bald ab'
                    ? warningOrange.withValues(alpha: 0.16)
                    : colors.bgSurface,
                side: BorderSide(
                  color: activeFilter == 'Läuft bald ab'
                      ? warningOrange
                      : warningOrange.withValues(alpha: 0.4),
                ),
                onPressed: () => onSelectFilter(
                  activeFilter == 'Läuft bald ab' ? 'Alle' : 'Läuft bald ab',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
