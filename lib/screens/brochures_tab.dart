import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/brochures_data.dart';
import '../data/provider_benefits_data.dart';
import '../models/brochure_item.dart';
import '../models/loyalty_card.dart';
import '../services/offers_feed_service.dart';
import '../theme/app_colors.dart';
import '../widgets/barcode_utils.dart';
import '../widgets/brand_badge.dart';
import '../widgets/expiry_badge.dart';

class BrochuresTab extends StatelessWidget {
  final TextEditingController searchController;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final List<LoyaltyCard> cards;
  final List<BrochureItem> customBrochures;
  final Set<String> favoriteBrochures;
  final bool offersFeedEnabled;
  final VoidCallback onRefreshOffers;
  final ValueChanged<LoyaltyCard> onOpenCard;
  final ValueChanged<String> onOpenBrochure;
  final ValueChanged<String> onTogglePin;
  final ValueChanged<BrochureItem> onDeleteCustomBrochure;

  const BrochuresTab({
    super.key,
    required this.searchController,
    required this.query,
    required this.onQueryChanged,
    required this.cards,
    required this.customBrochures,
    required this.favoriteBrochures,
    required this.offersFeedEnabled,
    required this.onRefreshOffers,
    required this.onOpenCard,
    required this.onOpenBrochure,
    required this.onTogglePin,
    required this.onDeleteCustomBrochure,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final q = query.trim().toLowerCase();
    final combined = [...customBrochures, ...brochuresList];
    final filtered = combined
        .where(
          (b) =>
              b.name.toLowerCase().contains(q) ||
              b.desc.toLowerCase().contains(q) ||
              b.category.toLowerCase().contains(q),
        )
        .toList();

    final pinned =
        filtered.where((b) => favoriteBrochures.contains(b.name)).toList()
          ..sort(
            (a, b) =>
                normalizeForSort(a.name).compareTo(normalizeForSort(b.name)),
          );
    final unpinned = filtered
        .where((b) => !favoriteBrochures.contains(b.name))
        .toList();

    final Map<String, List<BrochureItem>> grouped = {};
    for (final item in unpinned) {
      grouped.putIfAbsent(item.category, () => []).add(item);
    }

    final sortedCategories = grouped.keys.toList()
      ..sort((a, b) => normalizeForSort(a).compareTo(normalizeForSort(b)));

    for (final cat in sortedCategories) {
      grouped[cat]!.sort(
        (a, b) => normalizeForSort(a.name).compareTo(normalizeForSort(b.name)),
      );
    }

    final voucherCards = cards.where((c) {
      final bal = parseEuroAmount(c.balance);
      final hasBal = (bal != null && bal > 0) || c.balance.trim().isNotEmpty;
      if (!hasBal) return false;
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.balance.toLowerCase().contains(q);
    }).toList();

    final List<Object> rows = [
      _VouchersHeaderMarker(voucherCards),
      const _OffersStatusMarker(),
    ];
    if (pinned.isNotEmpty) {
      rows.add('Angepinnt');
      rows.addAll(pinned);
    }
    for (final cat in sortedCategories) {
      rows.add(cat);
      rows.addAll(grouped[cat]!);
    }
    if (pinned.isEmpty && sortedCategories.isEmpty) {
      rows.add(const _EmptyBrochuresMarker());
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: TextField(
            controller: searchController,
            onChanged: onQueryChanged,
            decoration: InputDecoration(
              hintText: 'Laden, Gutschein oder Kategorie suchen...',
              hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
              prefixIcon: Icon(Icons.search_rounded, color: colors.textMuted),
              suffixIcon: query.isNotEmpty
                  ? IconButton(
                      tooltip: 'Suche löschen',
                      onPressed: () {
                        searchController.clear();
                        onQueryChanged('');
                      },
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: colors.textMuted,
                      ),
                    )
                  : null,
              filled: true,
              fillColor: colors.bgSurface,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: colors.borderSubtle.withValues(alpha: 0.8),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: colors.borderSubtle.withValues(alpha: 0.8),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: accentBlue),
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            itemCount: rows.length,
            itemBuilder: (_, i) {
              final entry = rows[i];

              if (entry is _VouchersHeaderMarker) {
                return _buildVouchersBox(entry.vouchers, colors);
              }
              if (entry is _OffersStatusMarker) {
                return _buildOffersBar(colors);
              }
              if (entry is _EmptyBrochuresMarker) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'Keine Prospekte gefunden',
                      style: TextStyle(color: colors.textMuted),
                    ),
                  ),
                );
              }
              if (entry is String) {
                return Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 8, left: 4),
                  child: Text(
                    entry,
                    style: TextStyle(
                      color: colors.highlightBlue,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                );
              }

              final item = entry as BrochureItem;
              final isPinned = favoriteBrochures.contains(item.name);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: colors.bgElevated,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onOpenBrochure(item.url),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isPinned
                              ? accentBlue.withValues(alpha: 0.5)
                              : colors.borderSubtle.withValues(alpha: 0.75),
                        ),
                      ),
                      child: Row(
                        children: [
                          BrandBadge(
                            name: item.name,
                            colorHex: item.colorHex,
                            size: 42,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  item.desc,
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: isPinned ? 'Lösen' : 'Oben anpinnen',
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              onTogglePin(item.name);
                            },
                            icon: Icon(
                              isPinned
                                  ? Icons.push_pin_rounded
                                  : Icons.push_pin_outlined,
                              size: 19,
                              color: isPinned ? accentBlue : colors.textMuted,
                            ),
                          ),
                          if (item.isCustom)
                            IconButton(
                              tooltip: 'Eigenen Link löschen',
                              onPressed: () => onDeleteCustomBrochure(item),
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 19,
                                color: dangerRed,
                              ),
                            ),
                          Icon(
                            Icons.open_in_new,
                            color: colors.textMuted,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildVouchersBox(List<LoyaltyCard> voucherCards, AppColors colors) {
    final totalBalance = voucherCards.fold<double>(
      0,
      (sum, c) => sum + (parseEuroAmount(c.balance) ?? 0),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.bgSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: voucherCards.isNotEmpty
                ? successGreen.withValues(alpha: 0.45)
                : colors.borderSubtle.withValues(alpha: 0.8),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.confirmation_num_outlined,
                  size: 18,
                  color: successGreen,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Deine Gutscheine & Guthaben',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                if (totalBalance > 0)
                  Text(
                    formatEuroAmount(totalBalance),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: successGreen,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (voucherCards.isEmpty)
              Text(
                query.trim().isNotEmpty
                    ? 'Keine passenden Gutscheine zur Suche.'
                    : 'Hier liegen deine Gutscheine gesammelt bereit. Trage bei einer Karte ein Guthaben ein, um es hier und direkt in der Karte zu sehen.',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              )
            else
              ...voucherCards.map((c) {
                final badge = buildExpiryBadge(
                  c.expiresAt,
                  colors,
                  compact: true,
                );
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onOpenCard(c),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: colors.bgElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: colors.borderSubtle.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Row(
                        children: [
                          BrandBadge(
                            name: c.name,
                            colorHex: c.colorHex,
                            size: 32,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                if (badge != null) ...[
                                  const SizedBox(height: 2),
                                  badge,
                                ],
                              ],
                            ),
                          ),
                          Text(
                            c.balance.trim(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: successGreen,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: colors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildOffersBar(AppColors colors) {
    final offerCount = OffersFeedService.instance.offers.length;
    final statusText = !offersFeedEnabled
        ? 'Online-Angebote: in den Einstellungen deaktiviert'
        : (offerCount == 0
              ? 'Online-Angebote: noch nicht geladen'
              : 'Online-Angebote: $offerCount aktiv (Offline-Cache)');

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              statusText,
              style: TextStyle(fontSize: 12, color: colors.textMuted),
            ),
          ),
          if (offersFeedEnabled)
            TextButton.icon(
              onPressed: onRefreshOffers,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Aktualisieren'),
            ),
        ],
      ),
    );
  }
}

class _VouchersHeaderMarker {
  final List<LoyaltyCard> vouchers;
  const _VouchersHeaderMarker(this.vouchers);
}

class _OffersStatusMarker {
  const _OffersStatusMarker();
}

class _EmptyBrochuresMarker {
  const _EmptyBrochuresMarker();
}
