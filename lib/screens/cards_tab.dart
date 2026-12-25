import 'package:material_ui/material_ui.dart';

import '../data/card_presets.dart';
import '../data/provider_benefits_data.dart';
import '../models/loyalty_card.dart';
import '../theme/app_colors.dart';
import '../widgets/barcode_utils.dart';
import '../widgets/brand_badge.dart';
import '../widgets/expiry_badge.dart';
import '../widgets/voucher_summary_banner.dart';

class CardsTab extends StatelessWidget {
  final List<LoyaltyCard> cards;
  final TextEditingController searchController;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final String selectedFilter;
  final ValueChanged<String> onFilterChanged;
  final CardSortMode sortMode;
  final VoidCallback onCycleSortMode;
  final bool isGridView;
  final int Function(LoyaltyCard a, LoyaltyCard b) compareSmart;
  final ValueChanged<LoyaltyCard> onOpenCard;
  final ValueChanged<LoyaltyCard> onToggleFavorite;
  final void Function(int oldIndex, int newIndex) onReorder;

  const CardsTab({
    super.key,
    required this.cards,
    required this.searchController,
    required this.query,
    required this.onQueryChanged,
    required this.selectedFilter,
    required this.onFilterChanged,
    required this.sortMode,
    required this.onCycleSortMode,
    required this.isGridView,
    required this.compareSmart,
    required this.onOpenCard,
    required this.onToggleFavorite,
    required this.onReorder,
  });

  bool _isExpiringSoon(LoyaltyCard c) {
    final exp = c.expiresAt;
    if (exp == null) return false;
    final d = daysUntilExpiry(exp);
    return d >= 0 && d <= 30;
  }

  bool _isExpired(LoyaltyCard c) {
    final exp = c.expiresAt;
    if (exp == null) return false;
    return daysUntilExpiry(exp) < 0;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final usedCategories = cards.map((c) => c.category).toSet().toList()
      ..sort((a, b) => normalizeForSort(a).compareTo(normalizeForSort(b)));
    final hasFavorites = cards.any((c) => c.isFavorite);
    final hasVouchers = cards.any((c) => hasActiveVoucherBalance(c.balance));
    final hasExpiringSoon = cards.any(_isExpiringSoon);
    final hasExpired = cards.any(_isExpired);
    final filterOptions = [
      'Alle',
      if (hasFavorites) 'Favoriten',
      if (hasVouchers) 'Gutscheine',
      if (hasExpiringSoon) 'Läuft bald ab',
      if (hasExpired) 'Abgelaufen',
      ...usedCategories,
    ];

    final activeFilter = filterOptions.contains(selectedFilter)
        ? selectedFilter
        : 'Alle';

    final q = query.trim().toLowerCase();
    final filtered = cards.where((c) {
      if (activeFilter == 'Favoriten' && !c.isFavorite) return false;
      if (activeFilter == 'Gutscheine') {
        if (!hasActiveVoucherBalance(c.balance)) return false;
      } else if (activeFilter == 'Läuft bald ab') {
        if (!_isExpiringSoon(c)) return false;
      } else if (activeFilter == 'Abgelaufen') {
        if (!_isExpired(c)) return false;
      } else if (activeFilter != 'Alle' &&
          activeFilter != 'Favoriten' &&
          c.category != activeFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.number.toLowerCase().contains(q) ||
          c.note.toLowerCase().contains(q) ||
          c.balance.toLowerCase().contains(q) ||
          c.category.toLowerCase().contains(q);
    }).toList();

    if (sortMode == CardSortMode.smart) {
      filtered.sort(compareSmart);
    } else if (sortMode == CardSortMode.mostUsed) {
      filtered.sort((a, b) {
        final cmp = b.usageCount.compareTo(a.usageCount);
        if (cmp != 0) return cmp;
        return compareSmart(a, b);
      });
    }

    final canReorder =
        sortMode == CardSortMode.manual &&
        !isGridView &&
        activeFilter == 'Alle' &&
        q.isEmpty;
    final sortLabel = switch (sortMode) {
      CardSortMode.smart => 'Smart',
      CardSortMode.mostUsed => 'Oft',
      CardSortMode.manual => 'Manuell',
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: searchController,
                  onChanged: onQueryChanged,
                  decoration: InputDecoration(
                    hintText: 'Karte, Nummer oder Notiz suchen...',
                    hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: colors.textMuted,
                    ),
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
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: onCycleSortMode,
                icon: Icon(
                  sortMode == CardSortMode.manual
                      ? Icons.drag_indicator_rounded
                      : Icons.swap_vert_rounded,
                  size: 18,
                  color: sortMode == CardSortMode.smart
                      ? colors.textMuted
                      : accentBlue,
                ),
                label: Text(
                  sortLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: sortMode == CardSortMode.smart
                        ? colors.textPrimary
                        : accentBlue,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: colors.bgSurface,
                  side: BorderSide(
                    color: sortMode == CardSortMode.smart
                        ? colors.borderSubtle
                        : accentBlue,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (filterOptions.length > 1)
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              itemCount: filterOptions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final option = filterOptions[i];
                final isSelected = option == activeFilter;
                return ChoiceChip(
                  label: Text(option),
                  selected: isSelected,
                  onSelected: (_) => onFilterChanged(option),
                  showCheckmark: false,
                  backgroundColor: colors.bgSurface,
                  selectedColor: accentBlue.withValues(alpha: 0.2),
                  side: BorderSide(
                    color: isSelected
                        ? accentBlue
                        : colors.borderSubtle.withValues(alpha: 0.8),
                  ),
                  labelStyle: TextStyle(
                    color: isSelected ? colors.textPrimary : colors.textMuted,
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                );
              },
            ),
          ),
        VoucherSummaryBanner(
          cards: cards,
          activeFilter: activeFilter,
          onSelectFilter: onFilterChanged,
        ),
        Expanded(
          child: cards.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.credit_card_outlined,
                          size: 48,
                          color: colors.textMuted,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Noch keine Karten vorhanden',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Tippe unten rechts auf „+“, um deine erste Kundenkarte hinzuzufügen.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : filtered.isEmpty
              ? Center(
                  child: Text(
                    'Keine Karten gefunden',
                    style: TextStyle(color: colors.textMuted),
                  ),
                )
              : isGridView
              ? _buildCardGrid(filtered, colors)
              : (canReorder
                    ? _buildReorderableCardList(colors)
                    : _buildCardList(filtered, colors)),
        ),
      ],
    );
  }

  Widget _buildCardRow(
    LoyaltyCard card,
    AppColors colors, {
    Widget? trailingExtra,
  }) {
    final displayNum = formatCardNumberForDisplay(card.number);
    final subtitle = card.number.isNotEmpty
        ? '${card.format}  •  $displayNum${card.hasImage ? "  •  Bild" : ""}'
        : 'Foto / Screenshot';
    final expiryBadge = buildExpiryBadge(card.expiresAt, colors, compact: true);
    final showBalance = hasActiveVoucherBalance(card.balance);

    return Material(
      color: colors.bgElevated,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onOpenCard(card),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: card.isFavorite
                  ? favoriteGold.withValues(alpha: 0.6)
                  : colors.borderSubtle.withValues(alpha: 0.75),
            ),
          ),
          child: Row(
            children: [
              BrandBadge(name: card.name, colorHex: card.colorHex, size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            card.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (card.usageCount > 0) ...[
                          const SizedBox(width: 6),
                          Text(
                            '${card.usageCount}×',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (showBalance || expiryBadge != null) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (showBalance)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: successGreen.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: successGreen.withValues(alpha: 0.5),
                                ),
                              ),
                              child: Text(
                                card.balance.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: successGreen,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ?expiryBadge,
                        ],
                      ),
                    ],
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                    if (card.note.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        card.note.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.highlightBlue,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (card.hasImage)
                const Padding(
                  padding: EdgeInsets.only(right: 2),
                  child: Icon(
                    Icons.image_outlined,
                    color: accentBlue,
                    size: 18,
                  ),
                ),
              IconButton(
                onPressed: () => onToggleFavorite(card),
                tooltip: card.isFavorite
                    ? 'Aus Favoriten entfernen'
                    : 'Als Favorit markieren',
                icon: Icon(
                  card.isFavorite
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: card.isFavorite ? favoriteGold : colors.textMuted,
                ),
              ),
              ?trailingExtra,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardList(List<LoyaltyCard> filtered, AppColors colors) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      itemCount: filtered.length,
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _buildCardRow(filtered[i], colors),
      ),
    );
  }

  Widget _buildReorderableCardList(AppColors colors) {
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      itemCount: cards.length,
      onReorderItem: onReorder,
      itemBuilder: (_, i) {
        final card = cards[i];
        return Padding(
          key: ValueKey('card_${card.id}'),
          padding: const EdgeInsets.only(bottom: 10),
          child: _buildCardRow(
            card,
            colors,
            trailingExtra: ReorderableDragStartListener(
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(Icons.drag_handle_rounded, color: colors.textMuted),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCardGrid(List<LoyaltyCard> filtered, AppColors colors) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      itemCount: filtered.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        mainAxisExtent: 196,
      ),
      itemBuilder: (_, i) {
        final card = filtered[i];
        final cardAccent = parseHex(card.colorHex);
        final formatLabel = card.number.isNotEmpty ? card.format : 'FOTO';
        final expiryBadge = buildExpiryBadge(
          card.expiresAt,
          colors,
          compact: true,
        );
        final showBalance = hasActiveVoucherBalance(card.balance);

        return Material(
          color: colors.bgElevated,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => onOpenCard(card),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: card.isFavorite
                      ? favoriteGold.withValues(alpha: 0.6)
                      : colors.borderSubtle.withValues(alpha: 0.75),
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: -8,
                    right: -8,
                    child: IconButton(
                      onPressed: () => onToggleFavorite(card),
                      tooltip: card.isFavorite
                          ? 'Aus Favoriten entfernen'
                          : 'Als Favorit markieren',
                      iconSize: 20,
                      icon: Icon(
                        card.isFavorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: card.isFavorite
                            ? favoriteGold
                            : colors.textMuted,
                      ),
                    ),
                  ),
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 32,
                          height: 3,
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: cardAccent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        BrandBadge(
                          name: card.name,
                          colorHex: card.colorHex,
                          size: 50,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          card.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                formatLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (showBalance) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  card.balance.trim(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: successGreen,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (expiryBadge != null) ...[
                          const SizedBox(height: 6),
                          expiryBadge,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
