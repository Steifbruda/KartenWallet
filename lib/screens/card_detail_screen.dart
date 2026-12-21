import 'package:material_ui/material_ui.dart';

import 'dart:convert';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/backup_validator.dart';
import '../data/brochures_data.dart';
import '../models/loyalty_card.dart';
import '../theme/app_colors.dart';
import '../widgets/barcode_utils.dart';
import '../widgets/brand_badge.dart';
import '../widgets/expiry_badge.dart';
import 'fullscreen_barcode_screen.dart';

class CardDetailScreen extends StatefulWidget {
  final LoyaltyCard card;
  final VoidCallback onToggleFavorite;
  final ValueChanged<String> onBalanceChanged;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const CardDetailScreen({
    super.key,
    required this.card,
    required this.onToggleFavorite,
    required this.onBalanceChanged,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<CardDetailScreen> createState() => _CardDetailScreenState();
}

class _CardDetailScreenState extends State<CardDetailScreen>
    with WidgetsBindingObserver {
  // 0 = Code, 1 = Vorderseite, 2 = Rückseite
  late int _viewIndex;
  late bool _isFavorite;
  late String _balance;
  bool _showShareQr = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isFavorite = widget.card.isFavorite;
    _balance = widget.card.balance;
    if (widget.card.number.isNotEmpty) {
      _viewIndex = 0;
    } else if (widget.card.hasFrontImage) {
      _viewIndex = 1;
    } else {
      _viewIndex = 2;
    }
    _enableKeepAwakeAndBrightness();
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

  Barcode _resolveBarcode() {
    if (widget.card.format == 'QR') return Barcode.qrCode();
    if (widget.card.format == 'EAN13') return Barcode.ean13();
    return Barcode.code128();
  }

  String _prepareData() {
    if (widget.card.format == 'EAN13') {
      final digits = widget.card.number.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 12) return digits.substring(0, 12);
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

    final brochure = findBrochureForCardName(card.name);
    if (brochure == null) return null;
    final brochureUri = BackupValidator.parseSafeBrochureUri(brochure.url);
    return brochureUri?.toString();
  }

  Future<void> _openBrochure(String url) async {
    final uri = BackupValidator.parseSafeBrochureUri(url);
    if (uri == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ungültige Angebots-URL.')),
      );
      return;
    }

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.inAppBrowserView,
      );
      if (!launched) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Angebote & Prospekt konnten nicht geöffnet werden.'),
        ),
      );
    }
  }

  Future<void> _editBalanceDialog() async {
    final colors = AppColors.of(context);
    final ctrl = TextEditingController(text: _balance);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.bgSurface,
        title: const Text('Guthaben anpassen'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'z. B. 25,00 €',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Abbrechen'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: accentBlue,
              foregroundColor: Colors.white,
            ),
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null) {
      setState(() => _balance = result);
      widget.onBalanceChanged(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final card = widget.card;
    final hasCustomOfferUrl =
        BackupValidator.parseSafeBrochureUri(card.offerUrl) != null;
    final offerUrl = _resolveOfferUrl(card);
    final bannerColor = parseHex(card.colorHex);
    final fg = isDarkColor(bannerColor)
        ? Colors.white
        : const Color(0xFF111827);
    final frontBytes = decodeBase64Safe(card.imageBase64);
    final backBytes = decodeBase64Safe(card.backImageBase64);
    final hasCode = card.number.isNotEmpty;
    final formattedNumber = formatCardNumberForDisplay(card.number);
    final expiryBadge = buildExpiryBadge(card.expiresAt, colors);

    final segments = <ButtonSegment<int>>[
      if (hasCode)
        const ButtonSegment(
          value: 0,
          icon: Icon(Icons.qr_code_2),
          label: Text('Code'),
        ),
      if (frontBytes != null)
        const ButtonSegment(
          value: 1,
          icon: Icon(Icons.image_outlined),
          label: Text('Vorne'),
        ),
      if (backBytes != null)
        const ButtonSegment(
          value: 2,
          icon: Icon(Icons.flip_to_back_outlined),
          label: Text('Hinten'),
        ),
    ];

    final activeBytes = _viewIndex == 1
        ? frontBytes
        : (_viewIndex == 2 ? backBytes : null);
    final badgeLabel = _showShareQr
        ? 'TEILEN'
        : (_viewIndex == 0
              ? card.format
              : (_viewIndex == 1 ? 'VORNE' : 'HINTEN'));

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          card.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            onPressed: _shareSingleCard,
            tooltip: 'Karte teilen (kopieren)',
            icon: const Icon(Icons.share_outlined),
          ),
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
          IconButton(
            onPressed: widget.onEdit,
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Bearbeiten',
          ),
          IconButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  backgroundColor: colors.bgSurface,
                  title: const Text('Karte löschen?'),
                  content: Text('„${card.name}“ wirklich löschen?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Abbrechen'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onDelete();
                      },
                      style: TextButton.styleFrom(foregroundColor: dangerRed),
                      child: const Text('Löschen'),
                    ),
                  ],
                ),
              );
            },
            icon: const Icon(Icons.delete_outline, color: dangerRed),
            tooltip: 'Löschen',
          ),
        ],
      ),
      body: Padding(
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
            if (expiryBadge != null ||
                _balance.trim().isNotEmpty ||
                card.note.trim().isNotEmpty ||
                hasCustomOfferUrl) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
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
                        InkWell(
                          onTap: _editBalanceDialog,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: successGreen.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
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
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.edit,
                                  size: 12,
                                  color: successGreen,
                                ),
                              ],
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
            ],
            const SizedBox(height: 16),
            if (!_showShareQr && segments.length > 1) ...[
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  segments: segments,
                  selected: {_viewIndex},
                  onSelectionChanged: (s) =>
                      setState(() => _viewIndex = s.first),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Expanded(
              child: Container(
                width: double.infinity,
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
                    : activeBytes != null
                    ? InteractiveViewer(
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
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (hasCode)
                            BarcodeWidget(
                              barcode: _resolveBarcode(),
                              data: _prepareData(),
                              width: card.format == 'QR'
                                  ? 230
                                  : double.infinity,
                              height: card.format == 'QR' ? 230 : 140,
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
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => FullscreenBarcodeScreen(
                                          name: card.name,
                                          number: card.number,
                                          barcode: _resolveBarcode(),
                                          data: _prepareData(),
                                          isQr: card.format == 'QR',
                                        ),
                                      ),
                                    );
                                  },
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
            ),
          ],
        ),
      ),
    );
  }
}