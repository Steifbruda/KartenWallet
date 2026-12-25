import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/provider_benefits_data.dart';
import '../models/loyalty_card.dart';
import '../models/shopping_item.dart';
import '../theme/app_colors.dart';
import '../widgets/barcode_utils.dart';

class ShoppingTab extends StatelessWidget {
  final TextEditingController controller;
  final List<LoyaltyCard> cards;
  final List<ShoppingItem> items;
  final List<String> history;
  final String? selectedStore;
  final ValueChanged<String?> onSelectStore;
  final ValueChanged<String?> onAddItem;
  final VoidCallback onClearChecked;
  final void Function(int index, bool checked) onToggleItem;
  final void Function(int index, int delta) onChangeQuantity;
  final ValueChanged<int> onDeleteItem;
  final ValueChanged<LoyaltyCard> onOpenCard;
  final ValueChanged<String> onOpenCardForStore;
  final ValueChanged<String> onOpenBrochureForStore;

  const ShoppingTab({
    super.key,
    required this.controller,
    required this.cards,
    required this.items,
    required this.history,
    required this.selectedStore,
    required this.onSelectStore,
    required this.onAddItem,
    required this.onClearChecked,
    required this.onToggleItem,
    required this.onChangeQuantity,
    required this.onDeleteItem,
    required this.onOpenCard,
    required this.onOpenCardForStore,
    required this.onOpenBrochureForStore,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final storeNames = cards.map((c) => c.name).toSet().toList()
      ..sort((a, b) => normalizeForSort(a).compareTo(normalizeForSort(b)));
    final effectiveSelectedStore =
        selectedStore != null && storeNames.contains(selectedStore)
        ? selectedStore
        : null;
    final checkedCount = items.where((e) => e.checked).length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  onSubmitted: (_) => onAddItem(null),
                  decoration: InputDecoration(
                    hintText: 'Artikel hinzufügen (z. B. Milch, Brot)...',
                    hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                    filled: true,
                    fillColor: colors.bgSurface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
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
              IconButton.filled(
                tooltip: 'Artikel hinzufügen',
                onPressed: () => onAddItem(null),
                style: IconButton.styleFrom(
                  backgroundColor: accentBlue,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        if (storeNames.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ChoiceChip(
                  label: const Text('Kein Markt'),
                  selected: effectiveSelectedStore == null,
                  showCheckmark: false,
                  onSelected: (_) => onSelectStore(null),
                ),
                ...storeNames.map(
                  (s) => Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ChoiceChip(
                      label: Text(s),
                      selected: effectiveSelectedStore == s,
                      showCheckmark: false,
                      selectedColor: accentBlue.withValues(alpha: 0.2),
                      onSelected: (_) => onSelectStore(s),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (effectiveSelectedStore != null)
          Builder(
            builder: (_) {
              final matchingCard = cards
                  .where(
                    (c) =>
                        c.name.toLowerCase() ==
                        effectiveSelectedStore.toLowerCase(),
                  )
                  .firstOrNull;
              final matchingBalance = matchingCard != null
                  ? parseEuroAmount(matchingCard.balance)
                  : null;
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                child: Row(
                  children: [
                    if (matchingCard != null) ...[
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () => onOpenCard(matchingCard),
                          icon: const Icon(
                            Icons.credit_card_outlined,
                            size: 17,
                          ),
                          label: Text(
                            matchingBalance != null && matchingBalance > 0
                                ? 'Karte (${formatEuroAmount(matchingBalance)})'
                                : 'Karte öffnen',
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            onOpenBrochureForStore(effectiveSelectedStore),
                        icon: const Icon(Icons.local_offer_outlined, size: 17),
                        label: Text(
                          'Prospekt · $effectiveSelectedStore',
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.textPrimary,
                          side: BorderSide(color: colors.borderSubtle),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        if (history.isNotEmpty)
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
              itemCount: history.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) => ActionChip(
                label: Text(
                  '+ ${history[i]}',
                  style: const TextStyle(fontSize: 11),
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () => onAddItem(history[i]),
              ),
            ),
          ),
        if (checkedCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onClearChecked,
                icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                label: Text('$checkedCount erledigte entfernen'),
              ),
            ),
          ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(
                    'Einkaufsliste ist leer',
                    style: TextStyle(color: colors.textMuted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final item = items[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: colors.bgElevated,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: colors.borderSubtle.withValues(
                                alpha: 0.75,
                              ),
                            ),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            leading: Checkbox(
                              value: item.checked,
                              activeColor: accentBlue,
                              onChanged: (val) {
                                HapticFeedback.selectionClick();
                                onToggleItem(i, val ?? false);
                              },
                            ),
                            title: Text(
                              item.title,
                              style: TextStyle(
                                color: item.checked
                                    ? colors.textMuted
                                    : colors.textPrimary,
                                decoration: item.checked
                                    ? TextDecoration.lineThrough
                                    : null,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: item.storeName.isNotEmpty
                                ? InkWell(
                                    onTap: () =>
                                        onOpenCardForStore(item.storeName),
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        'Karte: ${item.storeName} →',
                                        style: TextStyle(
                                          color: colors.highlightBlue,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  )
                                : null,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Menge verringern',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.remove, size: 17),
                                  onPressed: item.quantity <= 1
                                      ? null
                                      : () {
                                          HapticFeedback.selectionClick();
                                          onChangeQuantity(i, -1);
                                        },
                                ),
                                Text(
                                  '${item.quantity}×',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Menge erhöhen',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.add, size: 17),
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    onChangeQuantity(i, 1);
                                  },
                                ),
                                IconButton(
                                  tooltip: 'Artikel löschen',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => onDeleteItem(i),
                                  icon: Icon(
                                    Icons.delete_outline,
                                    color: colors.textMuted,
                                    size: 20,
                                  ),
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
}
