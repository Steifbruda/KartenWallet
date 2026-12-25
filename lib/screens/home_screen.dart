import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/backup_crypto.dart';
import '../data/backup_validator.dart';
import '../data/brand_matcher.dart';
import '../data/brochures_data.dart';
import '../data/card_image_store.dart';
import '../data/card_presets.dart';
import '../models/brochure_item.dart';
import '../models/json_helpers.dart';
import '../models/loyalty_card.dart';
import '../models/receipt_entry.dart';
import '../models/shopping_item.dart';
import '../services/app_lock_controller.dart';
import '../services/expiry_notification_service.dart';
import '../services/offers_feed_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_info_dialogs.dart';
import '../widgets/backup_sheet.dart';
import '../widgets/barcode_utils.dart';
import 'brochures_tab.dart';
import 'card_detail_screen.dart';
import 'card_form_sheet.dart';
import 'cards_tab.dart';
import 'settings_tab.dart';
import 'shopping_tab.dart';

class HomeScreen extends StatefulWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final AppLockController appLock;

  const HomeScreen({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.appLock,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _storageKey = 'kartenwallet_cards_v1';
  static const String _viewModeKey = 'kartenwallet_grid_view_v1';
  static const String _sortModeKey = 'kartenwallet_sort_mode_v1';
  static const String _shoppingKey = 'kartenwallet_shopping_v1';
  static const String _historyKey = 'kartenwallet_shopping_history_v1';
  static const String _customBrochuresKey = 'kartenwallet_custom_brochures_v1';
  static const String _favBrochuresKey = 'kartenwallet_fav_brochures_v1';
  static const String _onboardingSeenKey = 'kartenwallet_onboarding_seen_v1';

  final QuickActions _quickActions = const QuickActions();
  final TextEditingController _shoppingCtrl = TextEditingController();
  final TextEditingController _cardSearchCtrl = TextEditingController();
  final TextEditingController _brochureSearchCtrl = TextEditingController();

  int _tabIndex = 0;
  bool _isGridView = false;
  CardSortMode _sortMode = CardSortMode.smart;
  bool _offersFeedEnabled = true;

  List<LoyaltyCard> _cards = [];
  List<ShoppingItem> _shoppingItems = [];
  List<String> _shoppingHistory = [];
  List<BrochureItem> _customBrochures = [];
  Set<String> _favoriteBrochures = {};

  String _cardQuery = '';
  String _selectedFilter = 'Alle';
  String _brochureQuery = '';
  String? _selectedShoppingStore;

  @override
  void initState() {
    super.initState();
    widget.appLock.addListener(_onAppLockChanged);
    _loadState();
    _initQuickActions();
  }

  void _onAppLockChanged() {
    if (mounted) setState(() {});
  }

  void _initQuickActions() {
    if (kIsWeb) return;
    try {
      _quickActions.initialize((String type) {
        if (!mounted) return;
        widget.appLock.runAfterUnlock(() {
          if (!mounted) return;
          if (type == 'scan') {
            setState(() => _tabIndex = 0);
            _openCardForm();
          } else if (type == 'shopping') {
            setState(() => _tabIndex = 1);
          }
        });
      });
      _quickActions.setShortcutItems(const [
        ShortcutItem(type: 'scan', localizedTitle: 'Karte hinzufügen'),
        ShortcutItem(type: 'shopping', localizedTitle: 'Einkaufsliste'),
      ]);
    } catch (_) {}
  }

  int _compareSmart(LoyaltyCard a, LoyaltyCard b) {
    if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
    final aTime = a.lastUsedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final bTime = b.lastUsedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final timeCmp = bTime.compareTo(aTime);
    if (timeCmp != 0) return timeCmp;
    return normalizeForSort(a.name).compareTo(normalizeForSort(b.name));
  }

  @override
  void dispose() {
    widget.appLock.removeListener(_onAppLockChanged);
    _shoppingCtrl.dispose();
    _cardSearchCtrl.dispose();
    _brochureSearchCtrl.dispose();
    super.dispose();
  }

  Future<T?> runWithoutAppLock<T>(Future<T> Function() action) {
    return widget.appLock.runWithoutAppLock(action);
  }

  void _showSnack(String message) {
    if (!mounted || message.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _copyToClipboard(String text, String successMsg) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      HapticFeedback.mediumImpact();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _toggleAppLock() async {
    final result = await widget.appLock.toggleAppLock();
    if (!mounted) return;
    if (result.message.isNotEmpty) {
      _showSnack(result.message);
    }
  }

  Future<void> _toggleOffersFeed(bool value) async {
    await OffersFeedService.instance.setEnabled(value);
    if (!mounted) return;
    setState(() => _offersFeedEnabled = value);
    if (value) {
      unawaited(_initOffersFeed(force: true));
      _showSnack('Online-Angebote aktiviert');
    } else {
      _showSnack('Online-Angebote deaktiviert (rein lokal)');
    }
  }

  void _reconcileSelectedShoppingStore() {
    if (_selectedShoppingStore == null) return;
    final stillExists = _cards.any((c) => c.name == _selectedShoppingStore);
    if (!stillExists) {
      _selectedShoppingStore = null;
    }
  }

  /// Stellt sicher, dass jede Karte eine eindeutige positive ID und eindeutige
  /// Kassenbon-IDs besitzt (verhindert Duplicate-Key-Crashes & Fehlzuordnungen).
  List<LoyaltyCard> _normalizeImportedIds(List<LoyaltyCard> input) {
    final usedCardIds = <int>{};
    var nextId = 1;
    for (final c in input) {
      if (c.id >= nextId) nextId = c.id + 1;
    }

    return input.map((card) {
      var id = card.id;
      if (id <= 0 || usedCardIds.contains(id)) {
        while (usedCardIds.contains(nextId)) {
          nextId++;
        }
        id = nextId++;
      }
      usedCardIds.add(id);

      final usedReceiptIds = <String>{};
      final normalizedReceipts = card.receipts.map((r) {
        var rId = r.id.trim();
        if (rId.isEmpty || usedReceiptIds.contains(rId)) {
          rId = ReceiptEntry.generateId();
        }
        usedReceiptIds.add(rId);
        return rId == r.id
            ? r
            : ReceiptEntry(
                id: rId,
                title: r.title,
                date: r.date,
                amount: r.amount,
                imageRef: r.imageRef,
              );
      }).toList();

      return card.copyWith(id: id, receipts: normalizedReceipts);
    }).toList();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final savedGrid = prefs.getBool(_viewModeKey) ?? false;
    final savedSort = prefs.getString(_sortModeKey);
    final raw = prefs.getString(_storageKey);
    final rawShopping = prefs.getString(_shoppingKey);
    final rawBrochures = prefs.getString(_customBrochuresKey);

    final List<LoyaltyCard> loaded = raw == null || raw.isEmpty
        ? []
        : _normalizeImportedIds(
            decodeJsonList<LoyaltyCard>(raw, LoyaltyCard.fromJson),
          );

    final shopping = decodeJsonList<ShoppingItem>(
      rawShopping,
      ShoppingItem.fromJson,
    );
    final customBrochures = decodeJsonList<BrochureItem>(
      rawBrochures,
      BrochureItem.fromJson,
    );

    final savedLock = await widget.appLock.loadFromPrefs();

    if (!mounted) return;
    setState(() {
      _isGridView = savedGrid;
      _sortMode = switch (savedSort) {
        'mostUsed' => CardSortMode.mostUsed,
        'manual' => CardSortMode.manual,
        _ => CardSortMode.smart,
      };
      _cards = loaded;
      _shoppingItems = shopping;
      _shoppingHistory = prefs.getStringList(_historyKey) ?? [];
      _customBrochures = customBrochures;
      _favoriteBrochures = (prefs.getStringList(_favBrochuresKey) ?? [])
          .toSet();
    });

    if (!kIsWeb) {
      unawaited(_migrateLegacyCardImages());
    }

    _notifyExpiringCards();
    unawaited(_initOffersFeed());

    if (!savedLock && !(prefs.getBool(_onboardingSeenKey) ?? false)) {
      _showOnboardingDialog();
    }
  }

  void _showOnboardingDialog() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showOnboardingDialog(context, onOpenUrl: _openBrochure);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_onboardingSeenKey, true);
    });
  }

  Future<void> _migrateLegacyCardImages() async {
    if (kIsWeb) return;
    var changed = false;
    final migrated = <LoyaltyCard>[];

    for (final card in _cards) {
      final front = await CardImageStore.instance.persistImageValue(
        card.imageBase64,
        tag: 'card_${card.id}_front',
      );
      final back = await CardImageStore.instance.persistImageValue(
        card.backImageBase64,
        tag: 'card_${card.id}_back',
      );

      var receiptsChanged = false;
      final migratedReceipts = <ReceiptEntry>[];
      for (final r in card.receipts) {
        final persistedRef = await CardImageStore.instance.persistImageValue(
          r.imageRef,
          tag: 'receipt_${card.id}_${r.id}',
        );
        if (persistedRef != r.imageRef) {
          receiptsChanged = true;
          migratedReceipts.add(
            ReceiptEntry(
              id: r.id,
              title: r.title,
              date: r.date,
              amount: r.amount,
              imageRef: persistedRef,
            ),
          );
        } else {
          migratedReceipts.add(r);
        }
      }

      if (front != card.imageBase64 ||
          back != card.backImageBase64 ||
          receiptsChanged) {
        changed = true;
        migrated.add(
          card.copyWith(
            imageBase64: front,
            backImageBase64: back,
            receipts: migratedReceipts,
          ),
        );
      } else {
        migrated.add(card);
      }
    }

    if (changed && mounted) {
      setState(() => _cards = migrated);
      await _saveCards(syncNotifications: false);
    }
  }

  Future<void> _pruneOrphanedImages() async {
    if (kIsWeb) return;
    final activeRefs = <String>{
      for (final c in _cards) ...[
        c.imageBase64,
        c.backImageBase64,
        for (final r in c.receipts) r.imageRef,
      ],
    };
    await CardImageStore.instance.pruneOrphanedRefs(activeRefs);
  }

  void _notifyExpiringCards() {
    unawaited(
      ExpiryNotificationService.instance.syncCardExpiryReminders(_cards),
    );
    final soon = _cards.where((c) {
      final exp = c.expiresAt;
      if (exp == null) return false;
      final d = daysUntilExpiry(exp);
      return d >= 0 && d <= 7;
    }).toList();
    if (soon.isEmpty || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (soon.length == 1) {
        final d = daysUntilExpiry(soon.first.expiresAt!);
        final timing = switch (d) {
          0 => 'läuft heute ab',
          1 => 'läuft morgen ab',
          _ => 'läuft in $d Tagen ab',
        };
        _showSnack('Hinweis: „${soon.first.name}“ $timing.');
      } else {
        _showSnack(
          'Hinweis: ${soon.length} Karten laufen in den nächsten 7 Tagen ab.',
        );
      }
    });
  }

  Future<void> _initOffersFeed({bool force = false}) async {
    await OffersFeedService.instance.loadCache();
    if (mounted) {
      setState(() => _offersFeedEnabled = OffersFeedService.instance.enabled);
    }
    if (!OffersFeedService.instance.enabled) return;
    final updated = await OffersFeedService.instance.refresh(force: force);
    if (updated && mounted) setState(() {});
  }

  Future<void> _refreshOffersFeedManually() async {
    if (!_offersFeedEnabled) {
      _showSnack('Online-Angebote sind in den Einstellungen deaktiviert.');
      return;
    }
    final ok = await OffersFeedService.instance.refresh(force: true);
    if (!mounted) return;
    setState(() {});
    _showSnack(
      ok
          ? 'Angebote & Coupons aktualisiert (${OffersFeedService.instance.offers.length}).'
          : 'Offline oder Feed nicht erreichbar – lokaler Stand bleibt erhalten.',
    );
  }

  Future<void> _saveCards({bool syncNotifications = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_cards.map((c) => c.toJson()).toList()),
    );
    if (syncNotifications) {
      unawaited(
        ExpiryNotificationService.instance.syncCardExpiryReminders(_cards),
      );
    }
  }

  Future<void> _saveShopping() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _shoppingKey,
      jsonEncode(_shoppingItems.map((e) => e.toJson()).toList()),
    );
    await prefs.setStringList(_historyKey, _shoppingHistory);
  }

  Future<void> _saveBrochurePrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _customBrochuresKey,
      jsonEncode(_customBrochures.map((e) => e.toJson()).toList()),
    );
    await prefs.setStringList(_favBrochuresKey, _favoriteBrochures.toList());
  }

  Future<void> _toggleViewMode() async {
    HapticFeedback.selectionClick();
    setState(() => _isGridView = !_isGridView);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_viewModeKey, _isGridView);
  }

  Future<void> _cycleSortMode() async {
    HapticFeedback.selectionClick();
    final next = switch (_sortMode) {
      CardSortMode.smart => CardSortMode.mostUsed,
      CardSortMode.mostUsed => CardSortMode.manual,
      CardSortMode.manual => CardSortMode.smart,
    };
    setState(() => _sortMode = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sortModeKey, next.name);
    if (!mounted) return;
    final msg = switch (next) {
      CardSortMode.smart => 'Sortierung: Favoriten & zuletzt genutzt',
      CardSortMode.mostUsed => 'Sortierung: Meistgenutzte Karten zuerst',
      CardSortMode.manual =>
        'Manuelle Reihenfolge – Karten per Ziehen sortieren',
    };
    _showSnack(msg);
  }

  Future<void> _toggleFavorite(LoyaltyCard card) async {
    HapticFeedback.lightImpact();
    final idx = _cards.indexWhere((c) => c.id == card.id);
    if (idx < 0) return;
    final updated = _cards[idx].copyWith(isFavorite: !_cards[idx].isFavorite);
    setState(() => _cards[idx] = updated);
    await _saveCards(syncNotifications: false);
  }

  Future<void> _updateCardBalance(LoyaltyCard card, String newBalance) async {
    final idx = _cards.indexWhere((c) => c.id == card.id);
    if (idx < 0) return;
    setState(() => _cards[idx] = _cards[idx].copyWith(balance: newBalance));
    await _saveCards();
  }

  Future<void> _updateCardReceipts(
    LoyaltyCard card,
    List<ReceiptEntry> receipts,
  ) async {
    final idx = _cards.indexWhere((c) => c.id == card.id);
    if (idx < 0) return;
    setState(() => _cards[idx] = _cards[idx].copyWith(receipts: receipts));
    await _saveCards(syncNotifications: false);
  }

  void _showUndoSnackBar(
    String label,
    VoidCallback onUndo, {
    VoidCallback? onDismissed,
  }) {
    if (!mounted) return;
    var undone = false;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    final controller = messenger.showSnackBar(
      SnackBar(
        content: Text(label),
        action: SnackBarAction(
          label: 'Rückgängig',
          onPressed: () {
            undone = true;
            HapticFeedback.lightImpact();
            onUndo();
          },
        ),
      ),
    );
    controller.closed.then((_) {
      if (!undone && onDismissed != null) {
        onDismissed();
      }
    });
  }

  Future<({String json, int embeddedImages})> _buildBackupPayload() async {
    var embeddedImages = 0;
    final exportedCards = <Map<String, dynamic>>[];

    for (final card in _cards) {
      var front = card.imageBase64;
      var back = card.backImageBase64;

      if (!kIsWeb && CardImageStore.instance.isStoredRef(front)) {
        final bytes = await CardImageStore.instance.loadBytes(front);
        if (bytes != null && bytes.isNotEmpty) {
          front = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          embeddedImages++;
        } else {
          front = '';
        }
      }
      if (!kIsWeb && CardImageStore.instance.isStoredRef(back)) {
        final bytes = await CardImageStore.instance.loadBytes(back);
        if (bytes != null && bytes.isNotEmpty) {
          back = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          embeddedImages++;
        } else {
          back = '';
        }
      }

      final exportedReceipts = <ReceiptEntry>[];
      for (final receipt in card.receipts) {
        var imageRef = receipt.imageRef;
        if (!kIsWeb && CardImageStore.instance.isStoredRef(imageRef)) {
          final bytes = await CardImageStore.instance.loadBytes(imageRef);
          if (bytes != null && bytes.isNotEmpty) {
            imageRef = 'data:image/jpeg;base64,${base64Encode(bytes)}';
            embeddedImages++;
          } else {
            imageRef = '';
          }
        }
        exportedReceipts.add(
          ReceiptEntry(
            id: receipt.id,
            title: receipt.title,
            date: receipt.date,
            amount: receipt.amount,
            imageRef: imageRef,
          ),
        );
      }

      exportedCards.add(
        card
            .copyWith(
              imageBase64: front,
              backImageBase64: back,
              receipts: exportedReceipts,
            )
            .toJson(),
      );
    }

    final json = const JsonEncoder.withIndent('  ').convert({
      'schemaVersion': BackupValidator.supportedSchemaVersion,
      'app': 'KartenWallet',
      'exportedAt': DateTime.now().toIso8601String(),
      'cards': exportedCards,
    });
    return (json: json, embeddedImages: embeddedImages);
  }

  Future<void> _openBackupSheet() async {
    final colors = AppColors.of(context);
    final payload = await _buildBackupPayload();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => BackupSheet(
        cardCount: _cards.length,
        exportJson: payload.json,
        embeddedImages: payload.embeddedImages,
        onCopy: _copyToClipboard,
        onImport: _importCardsJson,
      ),
    );
  }

  bool _isDuplicateOnMerge(LoyaltyCard existing, LoyaltyCard incoming) {
    if (existing.name.toLowerCase() != incoming.name.toLowerCase()) {
      return false;
    }
    final existingNum = existing.number.trim();
    final incomingNum = incoming.number.trim();
    if (existingNum.isNotEmpty || incomingNum.isNotEmpty) {
      return existingNum == incomingNum;
    }
    // Reine Fotokarten ohne Nummer nur dann als Duplikat werten, wenn auch
    // die Bilddaten identisch sind.
    return existing.imageBase64 == incoming.imageBase64 &&
        existing.backImageBase64 == incoming.backImageBase64;
  }

  Future<({bool ok, String message})> _importCardsJson(
    String rawText, {
    required bool replace,
    String? password,
  }) async {
    try {
      var toParse = rawText;
      if (BackupCrypto.isEncryptedBackup(rawText)) {
        toParse = await BackupCrypto.decryptPayload(rawText, password ?? '');
      }
      final parsedResult = BackupValidator.parseCardsBackup(toParse);
      final normalized = _normalizeImportedIds(parsedResult.cards);

      var addedCount = 0;
      var skippedCount = 0;

      setState(() {
        if (replace) {
          _cards = normalized;
          addedCount = normalized.length;
        } else {
          int nextId = _cards.isEmpty
              ? 1
              : _cards.map((c) => c.id).reduce((a, b) => a > b ? a : b) + 1;
          for (final card in normalized) {
            final alreadyExists = _cards.any(
              (c) => _isDuplicateOnMerge(c, card),
            );
            if (!alreadyExists) {
              _cards.add(card.copyWith(id: nextId++));
              addedCount++;
            } else {
              skippedCount++;
            }
          }
        }
        _reconcileSelectedShoppingStore();
      });
      await _saveCards();

      if (!kIsWeb) {
        await _migrateLegacyCardImages();
        if (replace) {
          unawaited(_pruneOrphanedImages());
        }
      }

      final successMessage = replace
          ? '$addedCount Karten wiederhergestellt.'
          : (addedCount == 0
                ? 'Keine neuen Karten – alle $skippedCount waren bereits vorhanden.'
                : (skippedCount > 0
                      ? '$addedCount Karten importiert ($skippedCount bereits vorhanden).'
                      : '$addedCount Karten zum Bestand hinzugefügt.'));
      _showSnack(successMessage);
      return (ok: true, message: successMessage);
    } on FormatException catch (e) {
      return (ok: false, message: e.message);
    } catch (e) {
      return (ok: false, message: 'Import fehlgeschlagen: $e');
    }
  }

  Future<void> _openCardDetail(LoyaltyCard card) async {
    HapticFeedback.selectionClick();
    final idx = _cards.indexWhere((c) => c.id == card.id);
    final updatedCard = card.copyWith(
      lastUsedAt: DateTime.now(),
      usageCount: card.usageCount + 1,
    );
    if (idx >= 0) {
      setState(() => _cards[idx] = updatedCard);
      await _saveCards(syncNotifications: false);
    }

    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CardDetailScreen(
          card: updatedCard,
          customBrochures: _customBrochures,
          onToggleFavorite: () => _toggleFavorite(updatedCard),
          onBalanceChanged: (b) => _updateCardBalance(updatedCard, b),
          onReceiptsChanged: (r) => _updateCardReceipts(updatedCard, r),
          runExternalAction: (action) => runWithoutAppLock(action),
          onEdit: () {
            Navigator.of(context).pop();
            final current = _cards.firstWhere(
              (c) => c.id == card.id,
              orElse: () => updatedCard,
            );
            _openCardForm(existing: current);
          },
          onDelete: () async {
            final removedIdx = _cards.indexWhere((c) => c.id == card.id);
            if (removedIdx < 0) return;
            final removed = _cards[removedIdx];
            setState(() {
              _cards.removeAt(removedIdx);
              _reconcileSelectedShoppingStore();
            });
            await _saveCards();
            if (mounted) Navigator.of(context).pop();
            _showUndoSnackBar(
              '„${removed.name}“ gelöscht',
              () async {
                setState(
                  () => _cards.insert(
                    removedIdx.clamp(0, _cards.length),
                    removed,
                  ),
                );
                await _saveCards();
              },
              onDismissed: () {
                if (kIsWeb) return;
                unawaited(_pruneOrphanedImages());
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _openCardForm({
    LoyaltyCard? existing,
    String? initialName,
  }) async {
    final colors = AppColors.of(context);
    final result = await runWithoutAppLock(
      () => showModalBottomSheet<LoyaltyCard>(
        context: context,
        isScrollControlled: true,
        backgroundColor: colors.bgSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => CardFormSheet(
          existing: existing,
          initialName: initialName,
          nextId: _cards.isEmpty
              ? 1
              : _cards.map((c) => c.id).reduce((a, b) => a > b ? a : b) + 1,
        ),
      ),
    );

    if (result != null) {
      var persisted = result;
      if (!kIsWeb) {
        final front = await CardImageStore.instance.persistImageValue(
          result.imageBase64,
          tag: 'card_${result.id}_front',
        );
        final back = await CardImageStore.instance.persistImageValue(
          result.backImageBase64,
          tag: 'card_${result.id}_back',
        );
        persisted = result.copyWith(imageBase64: front, backImageBase64: back);

        if (existing != null) {
          if (existing.imageBase64 != persisted.imageBase64) {
            unawaited(CardImageStore.instance.deleteRef(existing.imageBase64));
          }
          if (existing.backImageBase64 != persisted.backImageBase64) {
            unawaited(
              CardImageStore.instance.deleteRef(existing.backImageBase64),
            );
          }
        }
      }

      if (!mounted) return;
      setState(() {
        final idx = _cards.indexWhere((c) => c.id == persisted.id);
        if (idx >= 0) {
          _cards[idx] = persisted;
        } else {
          _cards.add(persisted);
        }
        _reconcileSelectedShoppingStore();
      });
      await _saveCards();
    }
  }

  Future<void> _openBrochure(String url) async {
    final uri = BackupValidator.parseSafeBrochureUri(url);
    if (uri == null) {
      _showSnack('Ungültige Prospekt-URL.');
      return;
    }
    try {
      final launchedInApp = await runWithoutAppLock(
        () => launchUrl(uri, mode: LaunchMode.inAppBrowserView),
      );
      if (launchedInApp == true) return;

      final launchedExternal = await runWithoutAppLock(
        () => launchUrl(uri, mode: LaunchMode.externalApplication),
      );
      if (launchedExternal != true) {
        _showSnack('Link konnte nicht im Browser geöffnet werden.');
      }
    } catch (_) {
      _showSnack('Link konnte nicht im Browser geöffnet werden.');
    }
  }

  void _openBrochureForStore(String storeName) {
    final cardMatch = _cards
        .where((c) => c.name.toLowerCase() == storeName.toLowerCase())
        .toList();
    if (cardMatch.isNotEmpty) {
      final customUri = BackupValidator.parseSafeBrochureUri(
        cardMatch.first.offerUrl,
      );
      if (customUri != null) {
        _openBrochure(customUri.toString());
        return;
      }
    }

    if (_customBrochures.isNotEmpty) {
      final customBrochure = matchBrandEntry(
        storeName,
        _customBrochures.map((b) => MapEntry(b.name, b)),
      );
      if (customBrochure != null) {
        _openBrochure(customBrochure.url);
        return;
      }
    }

    final brochure = findBrochureForCardName(storeName);
    if (brochure != null) {
      _openBrochure(brochure.url);
    } else {
      _brochureSearchCtrl.text = storeName;
      setState(() {
        _brochureQuery = storeName;
        _tabIndex = 2;
      });
    }
  }

  Future<void> _addCustomBrochureDialog() async {
    final colors = AppColors.of(context);
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    String cat = cardCategories.first;
    String? nameError;
    String? urlError;

    final item = await showDialog<BrochureItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: colors.bgSurface,
          title: const Text('Eigenen Prospekt-Link hinzufügen'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  onChanged: (_) {
                    if (nameError != null) setLocal(() => nameError = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Markt / Name',
                    errorText: nameError,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  keyboardType: TextInputType.url,
                  onChanged: (_) {
                    if (urlError != null) setLocal(() => urlError = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'URL (https://...)',
                    errorText: urlError,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: cat,
                  decoration: const InputDecoration(
                    labelText: 'Kategorie',
                    border: OutlineInputBorder(),
                  ),
                  items: cardCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => cat = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen'),
            ),
            ElevatedButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                var rawUrl = urlCtrl.text.trim();
                if (name.isEmpty) {
                  setLocal(() => nameError = 'Bitte einen Namen eingeben.');
                  return;
                }
                if (rawUrl.isEmpty) {
                  setLocal(() => urlError = 'Bitte eine URL eingeben.');
                  return;
                }
                if (!rawUrl.startsWith('http://') &&
                    !rawUrl.startsWith('https://')) {
                  rawUrl = 'https://$rawUrl';
                }
                final parsedUri = BackupValidator.parseSafeBrochureUri(rawUrl);
                if (parsedUri == null) {
                  setLocal(
                    () => urlError =
                        'Bitte eine gültige http/https-URL eingeben.',
                  );
                  return;
                }
                Navigator.pop(
                  ctx,
                  BrochureItem(
                    name,
                    'Eigener Link',
                    '#2F81F7',
                    parsedUri.toString(),
                    cat,
                    isCustom: true,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: accentBlue,
                foregroundColor: Colors.white,
              ),
              child: const Text('Hinzufügen'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    urlCtrl.dispose();
    if (item != null) {
      HapticFeedback.lightImpact();
      setState(() {
        _customBrochures.add(item);
        _favoriteBrochures.add(item.name);
      });
      await _saveBrochurePrefs();
    }
  }

  Future<void> _addShoppingItem([String? presetTitle]) async {
    final text = (presetTitle ?? _shoppingCtrl.text).trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    final validStore =
        _selectedShoppingStore != null &&
            _cards.any((c) => c.name == _selectedShoppingStore)
        ? _selectedShoppingStore!
        : '';
    setState(() {
      _shoppingItems.insert(
        0,
        ShoppingItem(
          id: ShoppingItem.generateId(),
          title: text,
          storeName: validStore,
        ),
      );
      if (presetTitle == null) _shoppingCtrl.clear();
      _shoppingHistory.removeWhere(
        (e) => e.toLowerCase() == text.toLowerCase(),
      );
      _shoppingHistory.insert(0, text);
      if (_shoppingHistory.length > 10) {
        _shoppingHistory = _shoppingHistory.take(10).toList();
      }
    });
    await _saveShopping();
  }

  void _openCardForStore(String storeName) {
    final trimmed = storeName.trim();
    final exactMatch = _cards
        .where((c) => c.name.toLowerCase() == trimmed.toLowerCase())
        .firstOrNull;
    final matched =
        exactMatch ??
        matchBrandEntry(trimmed, _cards.map((c) => MapEntry(c.name, c)));
    if (matched != null) {
      _openCardDetail(matched);
    } else {
      setState(() => _tabIndex = 0);
      _openCardForm(initialName: trimmed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    final titleText = switch (_tabIndex) {
      0 => 'KartenWallet',
      1 => 'Einkaufsliste',
      2 => 'Prospekte & Gutscheine',
      _ => 'Einstellungen',
    };

    final sortLabel = switch (_sortMode) {
      CardSortMode.smart => 'Smart',
      CardSortMode.mostUsed => 'Oft',
      CardSortMode.manual => 'Manuell',
    };

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 20,
        toolbarHeight: 60,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(right: 8),
              decoration: const BoxDecoration(
                color: accentBlue,
                shape: BoxShape.circle,
              ),
            ),
            Flexible(
              child: Text(
                titleText,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  letterSpacing: 0.3,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (_tabIndex == 2)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: IconButton(
                onPressed: _addCustomBrochureDialog,
                tooltip: 'Eigenen Prospekt-Link hinzufügen',
                icon: Icon(Icons.add_link_rounded, color: colors.textMuted),
              ),
            ),
          if (_tabIndex == 0)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: IconButton(
                onPressed: _toggleViewMode,
                tooltip: _isGridView ? 'Listenansicht' : 'Kachelansicht',
                icon: Icon(
                  _isGridView
                      ? Icons.view_agenda_outlined
                      : Icons.grid_view_rounded,
                  color: colors.textMuted,
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            color: colors.borderSubtle.withValues(alpha: 0.7),
            height: 1,
          ),
        ),
      ),
      body: switch (_tabIndex) {
        0 => CardsTab(
          cards: _cards,
          searchController: _cardSearchCtrl,
          query: _cardQuery,
          onQueryChanged: (v) => setState(() => _cardQuery = v),
          selectedFilter: _selectedFilter,
          onFilterChanged: (f) => setState(() => _selectedFilter = f),
          sortMode: _sortMode,
          onCycleSortMode: _cycleSortMode,
          isGridView: _isGridView,
          compareSmart: _compareSmart,
          onOpenCard: _openCardDetail,
          onToggleFavorite: _toggleFavorite,
          onReorder: (oldIndex, newIndex) async {
            var targetIndex = newIndex;
            if (targetIndex > oldIndex) targetIndex -= 1;
            setState(() {
              final moved = _cards.removeAt(oldIndex);
              _cards.insert(targetIndex, moved);
            });
            await _saveCards(syncNotifications: false);
          },
        ),
        1 => ShoppingTab(
          controller: _shoppingCtrl,
          cards: _cards,
          items: _shoppingItems,
          history: _shoppingHistory,
          selectedStore: _selectedShoppingStore,
          onSelectStore: (s) => setState(() => _selectedShoppingStore = s),
          onAddItem: (preset) => _addShoppingItem(preset),
          onClearChecked: () async {
            final checkedCount = _shoppingItems.where((e) => e.checked).length;
            final backup = [..._shoppingItems];
            setState(() => _shoppingItems.removeWhere((e) => e.checked));
            await _saveShopping();
            _showUndoSnackBar('$checkedCount erledigte entfernt', () async {
              setState(() => _shoppingItems = backup);
              await _saveShopping();
            });
          },
          onToggleItem: (i, checked) async {
            setState(() {
              _shoppingItems[i] = _shoppingItems[i].copyWith(checked: checked);
              _shoppingItems = [
                ..._shoppingItems.where((e) => !e.checked),
                ..._shoppingItems.where((e) => e.checked),
              ];
            });
            await _saveShopping();
          },
          onChangeQuantity: (i, delta) async {
            final next = (_shoppingItems[i].quantity + delta).clamp(1, 999);
            setState(
              () => _shoppingItems[i] = _shoppingItems[i].copyWith(
                quantity: next,
              ),
            );
            await _saveShopping();
          },
          onDeleteItem: (i) async {
            final removed = _shoppingItems[i];
            setState(() => _shoppingItems.removeAt(i));
            await _saveShopping();
            _showUndoSnackBar('„${removed.title}“ gelöscht', () async {
              setState(
                () => _shoppingItems.insert(
                  i.clamp(0, _shoppingItems.length),
                  removed,
                ),
              );
              await _saveShopping();
            });
          },
          onOpenCard: _openCardDetail,
          onOpenCardForStore: _openCardForStore,
          onOpenBrochureForStore: _openBrochureForStore,
        ),
        2 => BrochuresTab(
          searchController: _brochureSearchCtrl,
          query: _brochureQuery,
          onQueryChanged: (v) => setState(() => _brochureQuery = v),
          cards: _cards,
          customBrochures: _customBrochures,
          favoriteBrochures: _favoriteBrochures,
          offersFeedEnabled: _offersFeedEnabled,
          onRefreshOffers: _refreshOffersFeedManually,
          onOpenCard: _openCardDetail,
          onOpenBrochure: _openBrochure,
          onTogglePin: (name) async {
            setState(() {
              if (_favoriteBrochures.contains(name)) {
                _favoriteBrochures.remove(name);
              } else {
                _favoriteBrochures.add(name);
              }
            });
            await _saveBrochurePrefs();
          },
          onDeleteCustomBrochure: (item) async {
            setState(() {
              _customBrochures.removeWhere(
                (b) => b.name == item.name && b.url == item.url,
              );
              final stillExists = [
                ..._customBrochures,
                ...brochuresList,
              ].any((b) => b.name == item.name);
              if (!stillExists) {
                _favoriteBrochures.remove(item.name);
              }
            });
            await _saveBrochurePrefs();
          },
        ),
        _ => SettingsTab(
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
          isGridView: _isGridView,
          onToggleViewMode: _toggleViewMode,
          sortLabel: sortLabel,
          onCycleSortMode: _cycleSortMode,
          appLockEnabled: widget.appLock.enabled,
          onToggleAppLock: _toggleAppLock,
          offersFeedEnabled: _offersFeedEnabled,
          onToggleOffersFeed: _toggleOffersFeed,
          cardCount: _cards.length,
          onOpenBackup: _openBackupSheet,
          onShowOnboarding: _showOnboardingDialog,
          onOpenUrl: _openBrochure,
        ),
      },
      floatingActionButton: _tabIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () => _openCardForm(),
              backgroundColor: accentBlue,
              foregroundColor: Colors.white,
              elevation: 3,
              icon: const Icon(Icons.add),
              label: const Text(
                'Neue Karte',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        backgroundColor: colors.bgSurface,
        indicatorColor: accentBlue.withValues(alpha: 0.22),
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) {
          HapticFeedback.selectionClick();
          setState(() => _tabIndex = i);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.credit_card_outlined),
            selectedIcon: Icon(Icons.credit_card, color: accentBlue),
            label: 'Karten',
          ),
          NavigationDestination(
            icon: Icon(Icons.checklist_rounded),
            selectedIcon: Icon(Icons.checklist_rounded, color: accentBlue),
            label: 'Einkauf',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book, color: accentBlue),
            label: 'Prospekte',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded, color: accentBlue),
            label: 'Einstellungen',
          ),
        ],
      ),
    );
  }
}
