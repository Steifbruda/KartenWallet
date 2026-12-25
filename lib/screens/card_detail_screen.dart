import 'dart:async';
import 'dart:convert';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/backup_validator.dart';
import '../data/brand_matcher.dart';
import '../data/brochures_data.dart';
import '../data/card_image_store.dart';
import '../data/provider_benefits_data.dart';
import '../models/brochure_item.dart';
import '../models/loyalty_card.dart';
import '../models/receipt_entry.dart';
import '../services/offers_feed_service.dart';
import '../services/platform_bridge.dart';
import '../theme/app_colors.dart';
import '../widgets/barcode_utils.dart';
import '../widgets/brand_badge.dart';
import '../widgets/expiry_badge.dart';
import '../widgets/receipts_sheet.dart';
import 'fullscreen_barcode_screen.dart';

class CardDetailScreen extends StatefulWidget {
  final LoyaltyCard card;
  final List<BrochureItem> customBrochures;
  final VoidCallback onToggleFavorite;
  final ValueChanged<String> onBalanceChanged;
  final ValueChanged<List<ReceiptEntry>>? onReceiptsChanged;
  final Future<void> Function(Future<void> Function() action)?
  runExternalAction;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const CardDetailScreen({
    super.key,
    required this.card,
    this.customBrochures = const [],
    required this.onToggleFavorite,
    required this.onBalanceChanged,
    this.onReceiptsChanged,
    this.runExternalAction,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<CardDetailScreen> createState() => _CardDetailScreenState();
}

enum _CardDetailMenuAction { shareText, edit, delete }

class _CardDetailScreenState extends State<CardDetailScreen>
    with WidgetsBindingObserver {
  // 0 = Code, 1 = Vorderseite, 2 = Rückseite
  late int _viewIndex;
  late bool _isFavorite;
  late String _balance;
  late List<ReceiptEntry> _receipts;
  Uint8List? _frontBytes;
  Uint8List? _backBytes;
  bool _isLoadingImages = false;
  bool _showShareQr = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isFavorite = widget.card.isFavorite;
    _balance = widget.card.balance;
    _receipts = [...widget.card.receipts];
    _frontBytes = decodeBase64Safe(widget.card.imageBase64);
    _backBytes = decodeBase64Safe(widget.card.backImageBase64);
    _viewIndex = _initialViewIndex();
    _loadStoredImages();
    _enableKeepAwakeAndBrightness();
  }

  int _initialViewIndex() {
    if (widget.card.number.isNotEmpty) return 0;
    if (widget.card.hasFrontImage) return 1;
    return 2;
  }

  Future<void> _loadStoredImages() async {
    final needFront =
        _frontBytes == null && widget.card.imageBase64.trim().isNotEmpty;
    final needBack =
        _backBytes == null && widget.card.backImageBase64.trim().isNotEmpty;
    if (!needFront && !needBack) return;

    setState(() => _isLoadingImages = true);
    final loadedFront = needFront
        ? await CardImageStore.instance.loadBytes(widget.card.imageBase64)
        : _frontBytes;
    final loadedBack = needBack
        ? await CardImageStore.instance.loadBytes(widget.card.backImageBase64)
        : _backBytes;

    if (!mounted) return;
    setState(() {
      _frontBytes = loadedFront;
      _backBytes = loadedBack;
      _isLoadingImages = false;
      if (_viewIndex == 1 && _frontBytes == null && _backBytes != null) {
        _viewIndex = 2;
      } else if (_viewIndex == 2 && _backBytes == null && _frontBytes != null) {
        _viewIndex = 1;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _disableKeepAwakeAndBrightness();
    } else if (state == AppLifecycleState.resumed && mounted) {
      _enableKeepAwakeAndBrightness();
    }
  }

  Future<void> _enableKeepAwakeAndBrightness() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
    if (kIsWeb) return;
    try {
      await ScreenBrightness.instance.setApplicationScreenBrightness(1.0);
    } catch (_) {}
  }

  Future<void> _disableKeepAwakeAndBrightness() async {
    try {
      await WakelockPlus.disable();
    } catch (_) {}
    if (kIsWeb) return;
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disableKeepAwakeAndBrightness();
    super.dispose();
  }

  Future<void> _runWithoutLock(Future<void> Function() action) async {
    final runner = widget.runExternalAction;
    if (runner != null) {
      await runner(action);
    } else {
      await action();
    }
  }

  Barcode _resolveBarcode() {
    return switch (widget.card.format) {
      'QR' => Barcode.qrCode(),
      'EAN13' => Barcode.ean13(),
      'EAN8' => Barcode.ean8(),
      'UPCA' => Barcode.upcA(),
      'AZTEC' => Barcode.aztec(),
      'DATAMATRIX' => Barcode.dataMatrix(),
      'PDF417' => Barcode.pdf417(),
      _ => Barcode.code128(),
    };
  }

  String _prepareData() {
    final digits = widget.card.number.replaceAll(RegExp(r'\D'), '');
    if (widget.card.format == 'EAN13' && digits.length >= 12) {
      return digits.substring(0, 12);
    }
    if (widget.card.format == 'EAN8' && digits.length >= 7) {
      return digits.substring(0, 7);
    }
    if (widget.card.format == 'UPCA' && digits.length >= 11) {
      return digits.substring(0, 11);
    }
    return widget.card.number;
  }

  String _shareQrPayload() => jsonEncode({
    'app': 'KartenWallet',
    'name': widget.card.name,
    'number': widget.card.number,
    'format': widget.card.format,
    'category': widget.card.category,
    if (_balance.trim().isNotEmpty) 'balance': _balance.trim(),
  });

  void _shareSingleCard() {
    final c = widget.card;
    final parts = [
      'KartenWallet – ${c.name}',
      if (c.number.isNotEmpty) 'Nummer: ${c.number} (${c.format})',
      'Kategorie: ${c.category}',
      if (_balance.trim().isNotEmpty) 'Guthaben: ${_balance.trim()}',
      if (c.note.trim().isNotEmpty) 'Notiz: ${c.note.trim()}',
    ];
    Clipboard.setData(ClipboardData(text: parts.join('\n')));
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Kartendaten zum Teilen kopiert')),
    );
  }

  String? _resolveOfferUrl(LoyaltyCard card) {
    final customUri = BackupValidator.parseSafeBrochureUri(card.offerUrl);
    if (customUri != null) return customUri.toString();

    if (widget.customBrochures.isNotEmpty) {
      final customMatch = matchBrandEntry(
        card.name,
        widget.customBrochures.map((b) => MapEntry(b.name, b)),
      );
      if (customMatch != null) {
        final uri = BackupValidator.parseSafeBrochureUri(customMatch.url);
        if (uri != null) return uri.toString();
      }
    }

    final brochure = findBrochureForCardName(card.name);
    if (brochure == null) return null;
    final brochureUri = BackupValidator.parseSafeBrochureUri(brochure.url);
    return brochureUri?.toString();
  }

  Future<void> _openBrochure(String url) async {
    final uri = BackupValidator.parseSafeBrochureUri(url);
    if (uri == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Ungültige Angebots-URL.')));
      return;
    }

    var opened = false;
    await _runWithoutLock(() async {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
        if (!opened) {
          opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      } catch (_) {
        opened = false;
      }
    });

    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Angebote & Prospekt konnten nicht geöffnet werden.'),
        ),
      );
    }
  }

  Future<void> _openProviderApp(ProviderBenefit benefit) async {
    if (PlatformBridge.isAndroid) {
      final pkg = benefit.androidPackage;
      if (pkg != null && pkg.isNotEmpty) {
        var opened = false;
        await _runWithoutLock(() async {
          opened = await PlatformBridge.launchAndroidPackage(pkg);
          if (opened) return;

          for (final raw in [
            'market://details?id=$pkg',
            'https://play.google.com/store/apps/details?id=$pkg',
          ]) {
            try {
              if (await launchUrl(
                Uri.parse(raw),
                mode: LaunchMode.externalApplication,
              )) {
                opened = true;
                return;
              }
            } catch (_) {}
          }
        });
        if (opened) return;
      }
    } else if (PlatformBridge.isIOS) {
      final appStoreUrl = benefit.appStoreUrl;
      if (appStoreUrl != null && appStoreUrl.isNotEmpty) {
        final uri = BackupValidator.parseSafeBrochureUri(appStoreUrl);
        if (uri != null) {
          var opened = false;
          await _runWithoutLock(() async {
            try {
              opened = await launchUrl(
                uri,
                mode: LaunchMode.externalApplication,
              );
            } catch (_) {
              opened = false;
            }
          });
          if (opened) return;
        }
      }
    }

    final fallback = benefit.couponsUrl;
    if (fallback != null && fallback.isNotEmpty) {
      await _openBrochure(fallback);
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${benefit.displayName}-App konnte nicht geöffnet werden.',
        ),
      ),
    );
  }

  Future<void> _openFullscreen() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FullscreenBarcodeScreen(
          name: widget.card.name,
          number: widget.card.number,
          barcode: _resolveBarcode(),
          data: _prepareData(),
          isQr: isSquare2dBarcodeFormat(widget.card.format),
        ),
      ),
    );
    if (mounted) {
      unawaited(_enableKeepAwakeAndBrightness());
    }
  }

  Future<void> _editBalanceDialog() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _BalanceEditDialog(initialBalance: _balance),
    );
    if (result != null && mounted) {
      setState(() => _balance = result);
      widget.onBalanceChanged(result);
    }
  }

  Future<void> _openReceiptsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.of(context).bgSurface,
      builder: (_) => ReceiptsSheet(
        cardName: widget.card.name,
        initialReceipts: _receipts,
        runExternalAction: widget.runExternalAction,
        onChanged: (updated) {
          setState(() => _receipts = updated);
          widget.onReceiptsChanged?.call(updated);
        },
      ),
    );
  }

  void _confirmDelete(AppColors colors) {
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.bgSurface,
        title: const Text('Karte löschen?'),
        content: Text('„${widget.card.name}“ wirklich löschen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogCtx);
              widget.onDelete();
            },
            style: TextButton.styleFrom(foregroundColor: dangerRed),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final card = widget.card;
    final hasCustomOfferUrl =
        BackupValidator.parseSafeBrochureUri(card.offerUrl) != null;
    final offerUrl = _resolveOfferUrl(card);
    final providerBenefit = findProviderBenefit(card.name);
    final liveOffers = OffersFeedService.instance.offersForCard(card.name);
    final bannerColor = parseHex(card.colorHex);
    final fg = isDarkColor(bannerColor)
        ? Colors.white
        : const Color(0xFF111827);
    final hasCode = card.number.isNotEmpty;
    final formattedNumber = formatCardNumberForDisplay(card.number);
    final expiryBadge = buildExpiryBadge(card.expiresAt, colors);
    final canOpenProviderApp =
        providerBenefit != null &&
        ((PlatformBridge.isAndroid && providerBenefit.androidPackage != null) ||
            (PlatformBridge.isIOS && providerBenefit.appStoreUrl != null));

    final segments = <ButtonSegment<int>>[
      if (hasCode)
        const ButtonSegment(
          value: 0,
          icon: Icon(Icons.qr_code_2),
          label: Text('Code'),
        ),
      if (_frontBytes != null || card.hasFrontImage)
        const ButtonSegment(
          value: 1,
          icon: Icon(Icons.image_outlined),
          label: Text('Vorne'),
        ),
      if (_backBytes != null || card.hasBackImage)
        const ButtonSegment(
          value: 2,
          icon: Icon(Icons.flip_to_back_outlined),
          label: Text('Hinten'),
        ),
    ];

    final effectiveViewIndex = segments.any((s) => s.value == _viewIndex)
        ? _viewIndex
        : (segments.isNotEmpty ? segments.first.value : 0);

    final activeBytes = effectiveViewIndex == 1
        ? _frontBytes
        : (effectiveViewIndex == 2 ? _backBytes : null);
    final badgeLabel = _showShareQr
        ? 'TEILEN'
        : (effectiveViewIndex == 0
              ? card.format
              : (effectiveViewIndex == 1 ? 'VORNE' : 'HINTEN'));
    final isSquareCode = isSquare2dBarcodeFormat(card.format);

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(
          card.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (hasCode)
            IconButton(
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() => _showShareQr = !_showShareQr);
              },
              tooltip: _showShareQr ? 'Zurück zur Karte' : 'Als QR-Code teilen',
              icon: Icon(
                _showShareQr
                    ? Icons.credit_card_rounded
                    : Icons.qr_code_2_rounded,
                color: _showShareQr ? accentBlue : colors.textPrimary,
              ),
            ),
          IconButton(
            onPressed: () {
              setState(() => _isFavorite = !_isFavorite);
              widget.onToggleFavorite();
            },
            tooltip: _isFavorite
                ? 'Aus Favoriten entfernen'
                : 'Als Favorit markieren',
            icon: Icon(
              _isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
              color: _isFavorite ? favoriteGold : colors.textPrimary,
            ),
          ),
          PopupMenuButton<_CardDetailMenuAction>(
            tooltip: 'Weitere Aktionen',
            onSelected: (action) {
              switch (action) {
                case _CardDetailMenuAction.shareText:
                  _shareSingleCard();
                case _CardDetailMenuAction.edit:
                  widget.onEdit();
                case _CardDetailMenuAction.delete:
                  _confirmDelete(colors);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _CardDetailMenuAction.shareText,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.share_outlined),
                  title: Text('Karte teilen (kopieren)'),
                ),
              ),
              PopupMenuItem(
                value: _CardDetailMenuAction.edit,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Bearbeiten'),
                ),
              ),
              PopupMenuItem(
                value: _CardDetailMenuAction.delete,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline, color: dangerRed),
                  title: Text('Löschen', style: TextStyle(color: dangerRed)),
                ),
              ),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: bannerColor,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  BrandBadge(
                    name: card.name,
                    colorHex: card.colorHex,
                    size: 52,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          card.name,
                          style: TextStyle(
                            color: fg,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${card.category}  •  ${card.usageCount}× genutzt',
                          style: TextStyle(
                            color: fg.withValues(alpha: 0.85),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badgeLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: colors.bgSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ?expiryBadge,
                      Semantics(
                        button: true,
                        label: _balance.trim().isEmpty
                            ? 'Guthaben eintragen'
                            : 'Guthaben ${_balance.trim()} bearbeiten',
                        child: InkWell(
                          onTap: _editBalanceDialog,
                          borderRadius: BorderRadius.circular(8),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: successGreen.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: successGreen.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _balance.trim().isEmpty
                                        ? 'Guthaben eintragen'
                                        : 'Guthaben: ${_balance.trim()}',
                                    style: const TextStyle(
                                      color: successGreen,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  const Icon(
                                    Icons.edit,
                                    size: 13,
                                    color: successGreen,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (hasCustomOfferUrl)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: accentBlue.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: accentBlue.withValues(alpha: 0.45),
                            ),
                          ),
                          child: const Text(
                            'Eigener Angebots-Link',
                            style: TextStyle(
                              color: accentBlue,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (card.note.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.sticky_note_2_outlined,
                          size: 16,
                          color: colors.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            card.note.trim(),
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (!_showShareQr && segments.length > 1) ...[
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  segments: segments,
                  selected: {effectiveViewIndex},
                  onSelectionChanged: (s) =>
                      setState(() => _viewIndex = s.first),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 280),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: colors.borderSubtle.withValues(alpha: 0.5),
                ),
              ),
              child: _showShareQr
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        BarcodeWidget(
                          barcode: Barcode.qrCode(),
                          data: _shareQrPayload(),
                          width: 230,
                          height: 230,
                          drawText: false,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Mit anderem Gerät scannen zum Teilen',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF111827),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  : effectiveViewIndex != 0
                  ? (_isLoadingImages && activeBytes == null
                        ? const Center(child: CircularProgressIndicator())
                        : activeBytes != null
                        ? SizedBox(
                            height: 320,
                            child: InteractiveViewer(
                              maxScale: 4,
                              child: Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.memory(
                                    activeBytes,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : const Center(
                            child: Text(
                              'Kartenfoto konnte nicht geladen werden.',
                              style: TextStyle(color: Color(0xFF111827)),
                            ),
                          ))
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (hasCode)
                          BarcodeWidget(
                            barcode: _resolveBarcode(),
                            data: _prepareData(),
                            width: isSquareCode ? 230 : double.infinity,
                            height: isSquareCode ? 230 : 140,
                            drawText: false,
                            errorBuilder: (_, error) => Text(
                              'Code konnte nicht erzeugt werden:\n$error',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: dangerRed),
                            ),
                          ),
                        const SizedBox(height: 20),
                        Text(
                          formattedNumber,
                          style: const TextStyle(
                            color: Color(0xFF111827),
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: card.number),
                                );
                                HapticFeedback.lightImpact();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Kartennummer kopiert'),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.copy,
                                size: 18,
                                color: Color(0xFF111827),
                              ),
                              label: const Text(
                                'Nummer kopieren',
                                style: TextStyle(color: Color(0xFF111827)),
                              ),
                            ),
                            if (hasCode)
                              OutlinedButton.icon(
                                onPressed: _openFullscreen,
                                icon: const Icon(
                                  Icons.screen_rotation_rounded,
                                  size: 18,
                                  color: Color(0xFF111827),
                                ),
                                label: const Text(
                                  'Groß / Querformat',
                                  style: TextStyle(color: Color(0xFF111827)),
                                ),
                              ),
                            if (offerUrl != null)
                              OutlinedButton.icon(
                                onPressed: () => _openBrochure(offerUrl),
                                icon: const Icon(
                                  Icons.local_offer_outlined,
                                  size: 18,
                                  color: Color(0xFF111827),
                                ),
                                label: const Text(
                                  'Angebote & Prospekt',
                                  style: TextStyle(color: Color(0xFF111827)),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
            ),
            if (providerBenefit != null || liveOffers.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: accentBlue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: accentBlue.withValues(alpha: 0.28)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.auto_awesome_outlined,
                          size: 16,
                          color: accentBlue,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            providerBenefit != null
                                ? 'Vorteile & Smart-Handoff · ${providerBenefit.displayName}'
                                : 'Aktuelle Angebote · ${card.name}',
                            style: const TextStyle(
                              color: accentBlue,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (providerBenefit?.usesDynamicAppCode == true)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.bgSurface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: accentBlue.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              'App-Code',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: colors.textMuted,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (providerBenefit != null &&
                        providerBenefit.checkoutTips.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ...providerBenefit.checkoutTips.map(
                        (tip) => Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(
                            '• $tip',
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (liveOffers.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ...liveOffers.map(
                        (offer) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: offer.url.isNotEmpty
                                ? () => _openBrochure(offer.url)
                                : null,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: colors.bgSurface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: accentBlue.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.only(top: 2),
                                    child: Icon(
                                      Icons.cloud_done_outlined,
                                      size: 14,
                                      color: accentBlue,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          offer.title,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                        if (offer.description.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 2,
                                            ),
                                            child: Text(
                                              offer.description,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: colors.textMuted,
                                              ),
                                            ),
                                          ),
                                        if (offer.validUntil.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 2,
                                            ),
                                            child: Text(
                                              'Gültig bis: ${offer.validUntil}',
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w600,
                                                color: accentBlue,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (offer.url.isNotEmpty)
                                    const Padding(
                                      padding: EdgeInsets.only(top: 2, left: 4),
                                      child: Icon(
                                        Icons.open_in_new,
                                        size: 13,
                                        color: accentBlue,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (providerBenefit != null &&
                            providerBenefit.couponsUrl != null)
                          OutlinedButton.icon(
                            onPressed: () =>
                                _openBrochure(providerBenefit.couponsUrl!),
                            icon: const Icon(
                              Icons.confirmation_num_outlined,
                              size: 16,
                            ),
                            label: const Text('Coupons & Vorteile'),
                          ),
                        if (canOpenProviderApp)
                          FilledButton.tonalIcon(
                            onPressed: () => _openProviderApp(providerBenefit),
                            icon: const Icon(Icons.open_in_new, size: 16),
                            label: Text('${providerBenefit.displayName}-App'),
                          ),
                        OutlinedButton.icon(
                          onPressed: _openReceiptsSheet,
                          icon: const Icon(
                            Icons.receipt_long_outlined,
                            size: 16,
                          ),
                          label: Text(
                            _receipts.isEmpty
                                ? 'Kassenbons'
                                : 'Kassenbons (${_receipts.length})',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _openReceiptsSheet,
                  icon: const Icon(Icons.receipt_long_outlined, size: 16),
                  label: Text(
                    _receipts.isEmpty
                        ? 'Kassenbons'
                        : 'Kassenbons (${_receipts.length})',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BalanceEditDialog extends StatefulWidget {
  final String initialBalance;

  const _BalanceEditDialog({required this.initialBalance});

  @override
  State<_BalanceEditDialog> createState() => _BalanceEditDialogState();
}

class _BalanceEditDialogState extends State<_BalanceEditDialog> {
  late final TextEditingController _ctrl;
  final TextEditingController _deltaCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialBalance);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _deltaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final liveAmount = parseEuroAmount(_ctrl.text);

    return AlertDialog(
      backgroundColor: colors.bgSurface,
      title: const Text('Guthaben / Gutschein verwalten'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _ctrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Aktuelles Guthaben',
                hintText: 'z. B. 25,00 €',
                border: OutlineInputBorder(),
              ),
            ),
            if (liveAmount != null) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _deltaCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Teilbetrag abziehen / aufladen',
                  hintText: 'z. B. 12,50',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.remove, size: 16),
                    label: const Text('Abziehen'),
                    onPressed: () {
                      final base = parseEuroAmount(_ctrl.text);
                      final delta = parseEuroAmount(_deltaCtrl.text);
                      if (base == null || delta == null || delta <= 0) return;
                      _ctrl.text = formatEuroAmount(base - delta);
                      _deltaCtrl.clear();
                      setState(() {});
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 16),
                    label: const Text('Aufladen'),
                    onPressed: () {
                      final base = parseEuroAmount(_ctrl.text);
                      final delta = parseEuroAmount(_deltaCtrl.text);
                      if (base == null || delta == null || delta <= 0) return;
                      _ctrl.text = formatEuroAmount(base + delta);
                      _deltaCtrl.clear();
                      setState(() {});
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.check_circle_outline, size: 16),
                    label: const Text('0,00 €'),
                    onPressed: () {
                      _ctrl.text = formatEuroAmount(0);
                      setState(() {});
                    },
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        ElevatedButton(
          onPressed: () {
            final raw = _ctrl.text.trim();
            final parsed = parseEuroAmount(raw);
            final finalText = raw.isEmpty
                ? ''
                : (parsed != null ? formatEuroAmount(parsed) : raw);
            Navigator.pop(context, finalText);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: accentBlue,
            foregroundColor: Colors.white,
          ),
          child: const Text('Speichern'),
        ),
      ],
    );
  }
}
