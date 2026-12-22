import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/backup_validator.dart';
import '../data/brochures_data.dart';
import '../data/card_image_store.dart';
import '../data/card_presets.dart';
import '../data/provider_benefits_data.dart';
import '../models/brochure_item.dart';
import '../models/json_helpers.dart';
import '../models/loyalty_card.dart';
import '../models/receipt_entry.dart';
import '../models/shopping_item.dart';
import '../services/expiry_notification_service.dart';
import '../services/offers_feed_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_info_dialogs.dart';
import '../widgets/barcode_utils.dart';
import '../widgets/brand_badge.dart';
import '../widgets/expiry_badge.dart';
import '../widgets/voucher_summary_banner.dart';
import 'card_detail_screen.dart';
import 'card_form_sheet.dart';
import 'settings_tab.dart';

class HomeScreen extends StatefulWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  const HomeScreen({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const String _storageKey = 'kartenwallet_cards_v1';
  static const String _viewModeKey = 'kartenwallet_grid_view_v1';
  static const String _sortModeKey = 'kartenwallet_sort_mode_v1';
  static const String _appLockKey = 'kartenwallet_app_lock_v1';
  static const String _shoppingKey = 'kartenwallet_shopping_v1';
  static const String _historyKey = 'kartenwallet_shopping_history_v1';
  static const String _customBrochuresKey = 'kartenwallet_custom_brochures_v1';
  static const String _favBrochuresKey = 'kartenwallet_fav_brochures_v1';
  static const String _onboardingSeenKey = 'kartenwallet_onboarding_seen_v1';

  final LocalAuthentication _localAuth = LocalAuthentication();
  final QuickActions _quickActions = const QuickActions();
  final TextEditingController _shoppingCtrl = TextEditingController();

  int _tabIndex = 0;
  bool _isGridView = false;
  CardSortMode _sortMode = CardSortMode.smart;
  bool _appLockEnabled = false;
  bool _isUnlocked = true;
  bool _isAuthenticating = false;
  bool _wentToBackground = false;
  bool _suppressLockOnce = false;
  Timer? _suppressLockTimer;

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
    WidgetsBinding.instance.addObserver(this);
    _loadState();
    _initQuickActions();
  }

  void _initQuickActions() {
    if (kIsWeb) return;
    try {
      _quickActions.initialize((String type) {
        if (!mounted) return;
        if (type == 'scan') {
          setState(() => _tabIndex = 0);
          _openCardForm();
        } else if (type == 'shopping') {
          setState(() => _tabIndex = 1);
        }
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
    _suppressLockTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _shoppingCtrl.dispose();
    super.dispose();
  }

  Future<T?> runWithoutAppLock<T>(Future<T> Function() action) async {
    _suppressLockTimer?.cancel();
    _suppressLockOnce = true;
    try {
      return await action();
    } finally {
      _suppressLockTimer = Timer(const Duration(milliseconds: 600), () {
        _suppressLockOnce = false;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (kIsWeb || !_appLockEnabled || _isAuthenticating) return;
    if (state == AppLifecycleState.paused) {
      if (!_suppressLockOnce) {
        _wentToBackground = true;
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_suppressLockOnce) {
        _suppressLockOnce = false;
        _wentToBackground = false;
        return;
      }
      if (_wentToBackground) {
        _wentToBackground = false;
        setState(() => _isUnlocked = false);
        _authenticate();
      }
    }
  }

  Future<bool> _authenticate() async {
    if (kIsWeb || _isAuthenticating) return true;
    setState(() => _isAuthenticating = true);
    try {
      final supported =
          await _localAuth.canCheckBiometrics ||
          await _localAuth.isDeviceSupported();
      if (!supported) {
        if (mounted) setState(() => _isUnlocked = true);
        return true;
      }
      final ok = await _localAuth.authenticate(
        localizedReason:
            'Bitte authentifiziere dich, um KartenWallet zu entsperren',
      );
      if (mounted) setState(() => _isUnlocked = ok);
      return ok;
    } catch (_) {
      return false;
    } finally {
      if (mounted) setState(() => _isAuthenticating = false);
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyToClipboard(String text, String successMsg) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      HapticFeedback.mediumImpact();
      _showSnack(successMsg);
    } catch (_) {
      _showSnack('Kopieren in die Zwischenablage fehlgeschlagen.');
    }
  }

  Future<void> _toggleAppLock() async {
    if (kIsWeb) {
      _showSnack('App-Lock ist in der Web-Version nicht verfügbar.');
      return;
    }
    final supported =
        await _localAuth.canCheckBiometrics ||
        await _localAuth.isDeviceSupported();
    if (!supported) {
      _showSnack(
        'Auf diesem Gerät ist keine Sperre (PIN/Biometrie) eingerichtet.',
      );
      return;
    }

    final ok = await _localAuth.authenticate(
      localizedReason: _appLockEnabled
          ? 'Bestätige zum Deaktivieren des App-Locks'
          : 'Bestätige zum Aktivieren des App-Locks',
    );
    if (!ok) return;

    final next = !_appLockEnabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_appLockKey, next);
    if (!mounted) return;
    setState(() {
      _appLockEnabled = next;
      _isUnlocked = true;
    });
    _showSnack(next ? 'App-Lock aktiviert' : 'App-Lock deaktiviert');
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final savedGrid = prefs.getBool(_viewModeKey) ?? false;
    final savedSort = prefs.getString(_sortModeKey);
    final savedLock = !kIsWeb && (prefs.getBool(_appLockKey) ?? false);
    final raw = prefs.getString(_storageKey);
    final rawShopping = prefs.getString(_shoppingKey);
    final rawBrochures = prefs.getString(_customBrochuresKey);

    final List<LoyaltyCard> loaded = raw == null || raw.isEmpty
        ? []
        : decodeJsonList<LoyaltyCard>(raw, LoyaltyCard.fromJson);

    final shopping = decodeJsonList<ShoppingItem>(
      rawShopping,
      ShoppingItem.fromJson,
    );
    final customBrochures = decodeJsonList<BrochureItem>(
      rawBrochures,
      BrochureItem.fromJson,
    );

    if (!mounted) return;
    setState(() {
      _isGridView = savedGrid;
      _sortMode = switch (savedSort) {
        'mostUsed' => CardSortMode.mostUsed,
        'manual' => CardSortMode.manual,
        _ => CardSortMode.smart,
      };
      _appLockEnabled = savedLock;
      _isUnlocked = !savedLock;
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

    if (savedLock) {
      _authenticate();
    } else if (!(prefs.getBool(_onboardingSeenKey) ?? false)) {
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
      if (front != card.imageBase64 || back != card.backImageBase64) {
        changed = true;
        migrated.add(card.copyWith(imageBase64: front, backImageBase64: back));
      } else {
        migrated.add(card);
      }
    }

    if (changed && mounted) {
      setState(() => _cards = migrated);
      await _saveCards();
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
    unawaited(ExpiryNotificationService.instance.syncCardExpiryReminders(_cards));
    final soon = _cards.where((c) {
      final exp = c.expiresAt;
      if (exp == null) return false;
      final d = daysUntilExpiry(exp);
      return d >= 0 && d <= 7;
    }).toList();
    if (soon.isEmpty || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showSnack(
        soon.length == 1
            ? 'Hinweis: „${soon.first.name}“ läuft in ${daysUntilExpiry(soon.first.expiresAt!)} Tagen ab.'
            : 'Hinweis: ${soon.length} Karten laufen in den nächsten 7 Tagen ab.',
      );
    });
  }

  Future<void> _saveCards() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_cards.map((c) => c.toJson()).toList()),
    );
    unawaited(ExpiryNotificationService.instance.syncCardExpiryReminders(_cards));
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
    await _saveCards();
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
    await _saveCards();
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
        }
      }
      if (!kIsWeb && CardImageStore.instance.isStoredRef(back)) {
        final bytes = await CardImageStore.instance.loadBytes(back);
        if (bytes != null && bytes.isNotEmpty) {
          back = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          embeddedImages++;
        }
      }

      exportedCards.add(
        card.copyWith(imageBase64: front, backImageBase64: back).toJson(),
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
    final importCtrl = TextEditingController();
    final payload = await _buildBackupPayload();
    if (!mounted) {
      importCtrl.dispose();
      return;
    }
    final exportJson = payload.json;
    final embeddedInfo = payload.embeddedImages > 0
        ? ' (inkl. ${payload.embeddedImages} eingebetteter Bilder)'
        : '';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Backup & Übertragung',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Sichere alle ${_cards.length} Karten$embeddedInfo als JSON (v${BackupValidator.supportedSchemaVersion}) oder kompaktes Paket für Handy & Web.',
                style: TextStyle(color: colors.textMuted, fontSize: 13),
              ),
              if (exportJson.length > 500 * 1024) ...[
                const SizedBox(height: 8),
                Text(
                  'Hinweis: Backup ist ca. ${(exportJson.length / 1024).round()} KB groß (eingebettete Fotos). Manche Android-Zwischenablagen kürzen sehr große Texte.',
                  style: TextStyle(
                    color: Colors.amber.shade700,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _copyToClipboard(
                        exportJson,
                        'Backup-JSON in Zwischenablage kopiert',
                      ),
                      icon: const Icon(Icons.copy_all_rounded, size: 18),
                      label: const Text('JSON kopieren'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accentBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final encoded = base64Encode(utf8.encode(exportJson));
                        _copyToClipboard(
                          encoded,
                          'Kompaktes Backup-Paket kopiert',
                        );
                      },
                      icon: const Icon(Icons.archive_outlined, size: 18),
                      label: const Text('Paket kopieren'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.textPrimary,
                        side: BorderSide(color: colors.borderSubtle),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Backup einfügen (Import)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: importCtrl,
                maxLines: 5,
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: 'JSON-Backup oder Paket hier einfügen...',
                  filled: true,
                  fillColor: colors.bgMain,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final ok = await _importCardsJson(
                          importCtrl.text,
                          replace: false,
                        );
                        if (ok && sheetCtx.mounted) Navigator.pop(sheetCtx);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.textPrimary,
                        side: BorderSide(color: colors.borderSubtle),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Zusammenführen'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final ok = await _importCardsJson(
                          importCtrl.text,
                          replace: true,
                        );
                        if (ok && sheetCtx.mounted) Navigator.pop(sheetCtx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: dangerRed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Alle ersetzen'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    importCtrl.dispose();
  }

  Future<bool> _importCardsJson(String rawText, {required bool replace}) async {
    try {
      final parsedResult = BackupValidator.parseCardsBackup(rawText);
      final parsed = parsedResult.cards;

      setState(() {
        if (replace) {
          _cards = parsed;
        } else {
          int nextId = _cards.isEmpty
              ? 1
              : _cards.map((c) => c.id).reduce((a, b) => a > b ? a : b) + 1;
          for (final card in parsed) {
            final alreadyExists = _cards.any(
              (c) =>
                  c.name.toLowerCase() == card.name.toLowerCase() &&
                  c.number == card.number,
            );
            if (!alreadyExists) {
              _cards.add(card.copyWith(id: nextId++));
            }
          }
        }
      });
      await _saveCards();

      if (!kIsWeb) {
        await _migrateLegacyCardImages();
        if (replace) {
          unawaited(_pruneOrphanedImages());
        }
      }

      _showSnack(
        replace
            ? '${parsed.length} Karten wiederhergestellt.'
            : 'Backup zusammengeführt.',
      );
      return true;
    } catch (e) {
      _showSnack('Import fehlgeschlagen: $e');
      return false;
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
      await _saveCards();
    }

    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CardDetailScreen(
          card: updatedCard,
          onToggleFavorite: () => _toggleFavorite(updatedCard),
          onBalanceChanged: (b) => _updateCardBalance(updatedCard, b),
          onReceiptsChanged: (r) => _updateCardReceipts(updatedCard, r),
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
            setState(() => _cards.removeAt(removedIdx));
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

    final brochure = findBrochureForCardName(storeName);
    if (brochure != null) {
      _openBrochure(brochure.url);
    } else {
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
                  decoration: const InputDecoration(
                    labelText: 'Markt / Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'URL (https://...)',
                    border: OutlineInputBorder(),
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
                if (name.isEmpty || rawUrl.isEmpty) return;
                if (!rawUrl.startsWith('http://') &&
                    !rawUrl.startsWith('https://')) {
                  rawUrl = 'https://$rawUrl';
                }
                final parsedUri = BackupValidator.parseSafeBrochureUri(rawUrl);
                if (parsedUri == null) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Bitte eine gültige http/https-URL eingeben.',
                      ),
                    ),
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
    setState(() {
      _shoppingItems.insert(
        0,
        ShoppingItem(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          title: text,
          storeName: _selectedShoppingStore ?? '',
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
    final match = _cards
        .where((c) => c.name.toLowerCase().contains(storeName.toLowerCase()))
        .toList();
    if (match.isNotEmpty) {
      _openCardDetail(match.first);
    } else {
      setState(() => _tabIndex = 0);
      _openCardForm(initialName: storeName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    if (_appLockEnabled && !_isUnlocked) {
      return Scaffold(
        body: Center(
          child: Padding(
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
                  onPressed: _isAuthenticating ? null : _authenticate,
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
      );
    }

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
        0 => _buildCardsTab(colors),
        1 => _buildShoppingTab(colors),
        2 => _buildBrochuresTab(colors),
        _ => SettingsTab(
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
          isGridView: _isGridView,
          onToggleViewMode: _toggleViewMode,
          sortLabel: sortLabel,
          onCycleSortMode: _cycleSortMode,
          appLockEnabled: _appLockEnabled,
          onToggleAppLock: _toggleAppLock,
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

  Widget _buildCardsTab(AppColors colors) {
    final usedCategories = _cards.map((c) => c.category).toSet().toList()
      ..sort((a, b) => normalizeForSort(a).compareTo(normalizeForSort(b)));
    final hasFavorites = _cards.any((c) => c.isFavorite);
    final hasVouchers = _cards.any((c) {
      final v = parseEuroAmount(c.balance);
      return v != null && v > 0;
    });
    final hasExpiringSoon = _cards.any(
      (c) => c.expiresAt != null && daysUntilExpiry(c.expiresAt!) <= 30,
    );
    final filterOptions = [
      'Alle',
      if (hasFavorites) 'Favoriten',
      if (hasVouchers) 'Gutscheine',
      if (hasExpiringSoon) 'Läuft bald ab',
      ...usedCategories,
    ];

    final activeFilter = filterOptions.contains(_selectedFilter)
        ? _selectedFilter
        : 'Alle';

    final q = _cardQuery.trim().toLowerCase();
    final filtered = _cards.where((c) {
      if (activeFilter == 'Favoriten' && !c.isFavorite) return false;
      if (activeFilter == 'Gutscheine') {
        final v = parseEuroAmount(c.balance);
        if (v == null || v <= 0) return false;
      } else if (activeFilter == 'Läuft bald ab') {
        if (c.expiresAt == null || daysUntilExpiry(c.expiresAt!) > 30) {
          return false;
        }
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

    if (_sortMode == CardSortMode.smart) {
      filtered.sort(_compareSmart);
    } else if (_sortMode == CardSortMode.mostUsed) {
      filtered.sort((a, b) {
        final cmp = b.usageCount.compareTo(a.usageCount);
        if (cmp != 0) return cmp;
        return _compareSmart(a, b);
      });
    }

    final canReorder =
        _sortMode == CardSortMode.manual &&
        !_isGridView &&
        activeFilter == 'Alle' &&
        q.isEmpty;
    final sortLabel = switch (_sortMode) {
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
                  onChanged: (v) => setState(() => _cardQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Karte, Nummer oder Notiz suchen...',
                    hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: colors.textMuted,
                    ),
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
              if (!_isGridView) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _cycleSortMode,
                  icon: Icon(
                    _sortMode == CardSortMode.manual
                        ? Icons.drag_indicator_rounded
                        : Icons.swap_vert_rounded,
                    size: 18,
                    color: _sortMode == CardSortMode.smart
                        ? colors.textMuted
                        : accentBlue,
                  ),
                  label: Text(
                    sortLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _sortMode == CardSortMode.smart
                          ? colors.textPrimary
                          : accentBlue,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: colors.bgSurface,
                    side: BorderSide(
                      color: _sortMode == CardSortMode.smart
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
                  onSelected: (_) => setState(() => _selectedFilter = option),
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
          cards: _cards,
          activeFilter: activeFilter,
          onSelectFilter: (f) => setState(() => _selectedFilter = f),
        ),
        Expanded(
          child: _cards.isEmpty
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
              : _isGridView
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

    return Material(
      color: colors.bgElevated,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openCardDetail(card),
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
                        if (card.balance.trim().isNotEmpty) ...[
                          const SizedBox(width: 8),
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
                              style: const TextStyle(
                                color: successGreen,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        if (expiryBadge != null) ...[
                          const SizedBox(width: 6),
                          expiryBadge,
                        ],
                      ],
                    ),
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
                onPressed: () => _toggleFavorite(card),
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
      itemCount: _cards.length,
      onReorderItem: (oldIndex, newIndex) async {
        var targetIndex = newIndex;
        if (targetIndex > oldIndex) targetIndex -= 1;
        setState(() {
          final moved = _cards.removeAt(oldIndex);
          _cards.insert(targetIndex, moved);
        });
        await _saveCards();
      },
      itemBuilder: (_, i) {
        final card = _cards[i];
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
        childAspectRatio: 1.0,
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

        return Material(
          color: colors.bgElevated,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openCardDetail(card),
            child: Container(
              padding: const EdgeInsets.all(14),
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
                      onPressed: () => _toggleFavorite(card),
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
                          size: 52,
                        ),
                        const SizedBox(height: 10),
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
                            Text(
                              card.balance.trim().isNotEmpty
                                  ? card.balance.trim()
                                  : formatLabel,
                              style: TextStyle(
                                color: card.balance.trim().isNotEmpty
                                    ? successGreen
                                    : colors.textMuted,
                                fontSize: 11,
                                fontWeight: card.balance.trim().isNotEmpty
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            if (card.hasImage) ...[
                              const SizedBox(width: 5),
                              const Icon(
                                Icons.image_outlined,
                                color: accentBlue,
                                size: 13,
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

  Widget _buildShoppingTab(AppColors colors) {
    final storeNames = _cards.map((c) => c.name).toSet().toList()..sort();
    final checkedCount = _shoppingItems.where((e) => e.checked).length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _shoppingCtrl,
                  onSubmitted: (_) => _addShoppingItem(),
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
                onPressed: () => _addShoppingItem(),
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
                  selected: _selectedShoppingStore == null,
                  showCheckmark: false,
                  onSelected: (_) =>
                      setState(() => _selectedShoppingStore = null),
                ),
                ...storeNames.map(
                  (s) => Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ChoiceChip(
                      label: Text(s),
                      selected: _selectedShoppingStore == s,
                      showCheckmark: false,
                      selectedColor: accentBlue.withValues(alpha: 0.2),
                      onSelected: (_) =>
                          setState(() => _selectedShoppingStore = s),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_selectedShoppingStore != null)
          Builder(
            builder: (_) {
              final matchingCard = _cards
                  .where(
                    (c) =>
                        c.name.toLowerCase() ==
                        _selectedShoppingStore!.toLowerCase(),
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
                          onPressed: () => _openCardDetail(matchingCard),
                          icon: const Icon(Icons.credit_card_outlined, size: 17),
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
                            _openBrochureForStore(_selectedShoppingStore!),
                        icon: const Icon(Icons.local_offer_outlined, size: 17),
                        label: Text(
                          'Prospekt · ${_selectedShoppingStore!}',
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
        if (_shoppingHistory.isNotEmpty)
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
              itemCount: _shoppingHistory.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) => ActionChip(
                label: Text(
                  '+ ${_shoppingHistory[i]}',
                  style: const TextStyle(fontSize: 11),
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () => _addShoppingItem(_shoppingHistory[i]),
              ),
            ),
          ),
        if (checkedCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  final backup = [..._shoppingItems];
                  setState(() => _shoppingItems.removeWhere((e) => e.checked));
                  await _saveShopping();
                  _showUndoSnackBar(
                    '$checkedCount erledigte entfernt',
                    () async {
                      setState(() => _shoppingItems = backup);
                      await _saveShopping();
                    },
                  );
                },
                icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                label: Text('$checkedCount erledigte entfernen'),
              ),
            ),
          ),
        Expanded(
          child: _shoppingItems.isEmpty
              ? Center(
                  child: Text(
                    'Einkaufsliste ist leer',
                    style: TextStyle(color: colors.textMuted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                  itemCount: _shoppingItems.length,
                  itemBuilder: (_, i) {
                    final item = _shoppingItems[i];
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
                              onChanged: (val) async {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _shoppingItems[i] = item.copyWith(
                                    checked: val ?? false,
                                  );
                                  _shoppingItems = [
                                    ..._shoppingItems.where((e) => !e.checked),
                                    ..._shoppingItems.where((e) => e.checked),
                                  ];
                                });
                                await _saveShopping();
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
                                        _openCardForStore(item.storeName),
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
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.remove, size: 17),
                                  onPressed: item.quantity <= 1
                                      ? null
                                      : () async {
                                          HapticFeedback.selectionClick();
                                          setState(
                                            () => _shoppingItems[i] = item
                                                .copyWith(
                                                  quantity: item.quantity - 1,
                                                ),
                                          );
                                          await _saveShopping();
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
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.add, size: 17),
                                  onPressed: () async {
                                    HapticFeedback.selectionClick();
                                    setState(
                                      () => _shoppingItems[i] = item.copyWith(
                                        quantity: item.quantity + 1,
                                      ),
                                    );
                                    await _saveShopping();
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () async {
                                    final removed = _shoppingItems[i];
                                    setState(() => _shoppingItems.removeAt(i));
                                    await _saveShopping();
                                    _showUndoSnackBar(
                                      '„${removed.title}“ gelöscht',
                                      () async {
                                        setState(
                                          () => _shoppingItems.insert(
                                            i.clamp(0, _shoppingItems.length),
                                            removed,
                                          ),
                                        );
                                        await _saveShopping();
                                      },
                                    );
                                  },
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

  Future<void> _initOffersFeed() async {
    await OffersFeedService.instance.loadCache();
    if (mounted) setState(() {});
    final updated = await OffersFeedService.instance.refresh();
    if (updated && mounted) setState(() {});
  }

  Future<void> _refreshOffersFeedManually() async {
    final ok = await OffersFeedService.instance.refresh();
    if (!mounted) return;
    setState(() {});
    _showSnack(
      ok
          ? 'Angebote & Coupons aktualisiert (${OffersFeedService.instance.offers.length}).'
          : 'Offline oder Feed nicht erreichbar – lokaler Stand bleibt erhalten.',
    );
  }

  Widget _buildBrochuresTab(AppColors colors) {
    final q = _brochureQuery.trim().toLowerCase();
    final combined = [..._customBrochures, ...brochuresList];
    final filtered = combined
        .where(
          (b) =>
              b.name.toLowerCase().contains(q) ||
              b.desc.toLowerCase().contains(q) ||
              b.category.toLowerCase().contains(q),
        )
        .toList();

    final pinned =
        filtered.where((b) => _favoriteBrochures.contains(b.name)).toList()
          ..sort(
            (a, b) =>
                normalizeForSort(a.name).compareTo(normalizeForSort(b.name)),
          );
    final unpinned = filtered
        .where((b) => !_favoriteBrochures.contains(b.name))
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

    final List<Object> rows = [];
    if (pinned.isNotEmpty) {
      rows.add('Angepinnt');
      rows.addAll(pinned);
    }
    for (final cat in sortedCategories) {
      rows.add(cat);
      rows.addAll(grouped[cat]!);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: TextField(
            controller: null,
            onChanged: (v) => setState(() => _brochureQuery = v),
            decoration: InputDecoration(
              hintText: 'Laden oder Kategorie suchen...',
              hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
              prefixIcon: Icon(Icons.search_rounded, color: colors.textMuted),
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
        Builder(
          builder: (_) {
            final voucherCards = _cards.where((c) {
              final bal = parseEuroAmount(c.balance);
              return (bal != null && bal > 0) || c.balance.trim().isNotEmpty;
            }).toList();
            final totalBalance = voucherCards.fold<double>(
              0,
              (sum, c) => sum + (parseEuroAmount(c.balance) ?? 0),
            );
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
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
                        'Hier liegen deine Gutscheine gesammelt bereit. Trage bei einer Karte ein Guthaben ein, um es hier und direkt in der Karte zu sehen.',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textMuted,
                        ),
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
                            onTap: () => _openCardDetail(c),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: colors.bgElevated,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: colors.borderSubtle.withValues(
                                    alpha: 0.7,
                                  ),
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  OffersFeedService.instance.offers.isEmpty
                      ? 'Online-Angebote: noch nicht geladen'
                      : 'Online-Angebote: ${OffersFeedService.instance.offers.length} aktiv (Offline-Cache)',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
              ),
              TextButton.icon(
                onPressed: _refreshOffersFeedManually,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Aktualisieren'),
              ),
            ],
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Text(
                    'Keine Prospekte gefunden',
                    style: TextStyle(color: colors.textMuted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final entry = rows[i];
                    if (entry is String) {
                      return Padding(
                        padding: EdgeInsets.only(
                          top: i == 0 ? 2 : 16,
                          bottom: 8,
                          left: 4,
                        ),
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
                    final isPinned = _favoriteBrochures.contains(item.name);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: colors.bgElevated,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _openBrochure(item.url),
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
                                    : colors.borderSubtle.withValues(
                                        alpha: 0.75,
                                      ),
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                                  onPressed: () async {
                                    HapticFeedback.lightImpact();
                                    setState(() {
                                      if (isPinned) {
                                        _favoriteBrochures.remove(item.name);
                                      } else {
                                        _favoriteBrochures.add(item.name);
                                      }
                                    });
                                    await _saveBrochurePrefs();
                                  },
                                  icon: Icon(
                                    isPinned
                                        ? Icons.push_pin_rounded
                                        : Icons.push_pin_outlined,
                                    size: 19,
                                    color: isPinned
                                        ? accentBlue
                                        : colors.textMuted,
                                  ),
                                ),
                                if (item.isCustom)
                                  IconButton(
                                    tooltip: 'Eigenen Link löschen',
                                    onPressed: () async {
                                      setState(() {
                                        _customBrochures.removeWhere(
                                          (b) =>
                                              b.name == item.name &&
                                              b.url == item.url,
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
}