import 'package:material_ui/material_ui.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../data/backup_validator.dart';
import '../data/brochures_data.dart';
import '../data/card_image_store.dart';
import '../data/card_presets.dart';
import '../models/loyalty_card.dart';
import '../theme/app_colors.dart';
import '../widgets/barcode_utils.dart';
import '../widgets/brand_badge.dart';
import 'live_scanner_screen.dart';

class CardFormSheet extends StatefulWidget {
  final LoyaltyCard? existing;
  final String? initialName;
  final int nextId;

  static Map<String, String>? parseSharedCardQr(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['app'] != 'KartenWallet') return null;
      final name = (decoded['name'] as String?)?.trim() ?? '';
      final number = (decoded['number'] as String?)?.trim() ?? '';
      if (name.isEmpty && number.isEmpty) return null;
      return {
        'name': name,
        'number': number,
        'format': (decoded['format'] as String?)?.trim() ?? 'AUTO',
        'category': (decoded['category'] as String?)?.trim() ?? '',
        'balance': (decoded['balance'] as String?)?.trim() ?? '',
      };
    } catch (_) {
      return null;
    }
  }

  const CardFormSheet({
    super.key,
    this.existing,
    this.initialName,
    required this.nextId,
  });

  @override
  State<CardFormSheet> createState() => _CardFormSheetState();
}

class _CardFormSheetState extends State<CardFormSheet> {
  final ImagePicker _picker = ImagePicker();
  late TextEditingController _nameCtrl;
  late TextEditingController _numCtrl;
  late TextEditingController _noteCtrl;
  late TextEditingController _balanceCtrl;
  late TextEditingController _offerUrlCtrl;
  final FocusNode _numFocusNode = FocusNode();
  String _selectedPreset = '– Eigene Karte –';
  String _format = 'AUTO';
  String _colorHex = '#0050AA';
  String _category = 'Sonstiges';
  String _imageBase64 = '';
  String _backImageBase64 = '';
  Uint8List? _frontPreviewBytes;
  Uint8List? _backPreviewBytes;
  DateTime? _expiresAt;
  bool _isScanning = false;
  bool _suppressAutoSuggest = false;
  bool _showExtras = false;
  List<String> _suggestions = [];
  String _detectHint = 'Nummer eingeben oder oben scannen';
  String? _clipboardCandidate;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.existing?.name ?? widget.initialName ?? '',
    );
    _numCtrl = TextEditingController(text: widget.existing?.number ?? '');
    _noteCtrl = TextEditingController(text: widget.existing?.note ?? '');
    _balanceCtrl = TextEditingController(text: widget.existing?.balance ?? '');
    _offerUrlCtrl = TextEditingController(
      text: widget.existing?.offerUrl ?? '',
    );
    _format = widget.existing?.format == 'IMAGE'
        ? 'AUTO'
        : (widget.existing?.format ?? 'AUTO');
    _colorHex = widget.existing?.colorHex ?? '#0050AA';
    _category = widget.existing?.category ?? 'Sonstiges';
    _imageBase64 = widget.existing?.imageBase64 ?? '';
    _backImageBase64 = widget.existing?.backImageBase64 ?? '';
    _frontPreviewBytes = decodeBase64Safe(_imageBase64);
    _backPreviewBytes = decodeBase64Safe(_backImageBase64);
    _expiresAt = widget.existing?.expiresAt;
    _loadExistingImagePreviews();
    _showExtras =
        (widget.existing?.balance.trim().isNotEmpty ?? false) ||
        (widget.existing?.note.trim().isNotEmpty ?? false) ||
        (widget.existing?.offerUrl.trim().isNotEmpty ?? false) ||
        widget.existing?.expiresAt != null;
    _nameCtrl.addListener(_onNameChanged);
    _numCtrl.addListener(_updateHint);
    _updateHint();
    if (widget.existing == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _checkClipboardForCardNumber(),
      );
    }
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onNameChanged);
    _nameCtrl.dispose();
    _numCtrl.dispose();
    _numFocusNode.dispose();
    _noteCtrl.dispose();
    _balanceCtrl.dispose();
    _offerUrlCtrl.dispose();
    super.dispose();
  }

  static String? extractClipboardCardNumber(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.length < 4 || trimmed.length > 32) return null;
    if (trimmed.contains('\n') || trimmed.contains('\r')) return null;
    if (trimmed.contains('://')) return null;
    if (!RegExp(r'^[A-Za-z0-9\- ]+$').hasMatch(trimmed)) return null;
    final digitCount = RegExp(r'\d').allMatches(trimmed).length;
    if (digitCount < 4) return null;
    return trimmed;
  }

  Future<void> _checkClipboardForCardNumber() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final candidate = extractClipboardCardNumber(data?.text);
      if (!mounted || candidate == null) return;
      if (_numCtrl.text.trim() == candidate) return;
      setState(() => _clipboardCandidate = candidate);
    } catch (_) {
      // Zwischenablage ggf. vom System blockiert – still ignorieren.
    }
  }

  void _applyCardNumber(String value) {
    final cleaned = value.trim();
    if (cleaned.isEmpty) return;
    setState(() {
      _numCtrl.text = cleaned;
      _numCtrl.selection = TextSelection.collapsed(offset: cleaned.length);
      _clipboardCandidate = null;
    });
    _updateHint();
    HapticFeedback.selectionClick();
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      if (!mounted) return;
      if (text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Zwischenablage ist leer.')),
        );
        return;
      }
      _applyCardNumber(text);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Zwischenablage konnte nicht gelesen werden.'),
        ),
      );
    }
  }

  void _onNameChanged() {
    if (_suppressAutoSuggest || !mounted) return;
    final query = _nameCtrl.text.trim().toLowerCase();
    if (query.isEmpty) {
      setState(() => _suggestions = []);
      return;
    }

    final exactKey = findExactPresetKey(query);
    final matches = cardPresets.keys
        .where((k) => k.toLowerCase().contains(query))
        .take(5)
        .toList();

    setState(() {
      _suggestions = exactKey != null && matches.length == 1 ? [] : matches;
      if (exactKey != null && widget.existing == null) {
        final preset = findCardPreset(exactKey)!;
        _selectedPreset = exactKey;
        _colorHex = preset.colorHex;
        _format = preset.format;
        _category = inferCategoryForName(exactKey);
      }
    });
    if (exactKey != null && widget.existing == null) {
      _updateHint();
    }
  }

  void _applyPreset(String presetKey) {
    final preset = findCardPreset(presetKey);
    if (preset == null) return;
    _suppressAutoSuggest = true;
    setState(() {
      _selectedPreset = presetKey;
      _nameCtrl.text = presetKey;
      _nameCtrl.selection = TextSelection.collapsed(offset: presetKey.length);
      _colorHex = preset.colorHex;
      _format = preset.format;
      _category = inferCategoryForName(presetKey);
      _suggestions = [];
    });
    _suppressAutoSuggest = false;
    _updateHint();
    if (widget.existing == null && _numCtrl.text.trim().isEmpty) {
      _numFocusNode.requestFocus();
    }
  }

  void _updateHint() {
    if (!mounted) return;
    setState(() {
      if (_numCtrl.text.trim().isEmpty) {
        _detectHint = 'Nummer eingeben oder oben scannen';
      } else if (_format == 'AUTO') {
        _detectHint = detectBarcodeFormat(_numCtrl.text).$2;
      } else if (_format == 'EAN13') {
        _detectHint = 'Format: EAN-13 (12 oder 13 Ziffern)';
      } else if (_format == 'CODE128') {
        _detectHint = 'Format: Code 128 (flexibler Strichcode)';
      } else {
        _detectHint = 'Format: QR-Code';
      }
    });
  }

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final initial = _expiresAt ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(DateTime(2020)) ? now : initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2050),
    );
    if (picked != null && mounted) {
      setState(() => _expiresAt = picked);
    }
  }

  Future<void> _loadExistingImagePreviews() async {
    final needFront =
        _frontPreviewBytes == null && _imageBase64.trim().isNotEmpty;
    final needBack =
        _backPreviewBytes == null && _backImageBase64.trim().isNotEmpty;
    if (!needFront && !needBack) return;

    final front = needFront
        ? await CardImageStore.instance.loadBytes(_imageBase64)
        : _frontPreviewBytes;
    final back = needBack
        ? await CardImageStore.instance.loadBytes(_backImageBase64)
        : _backPreviewBytes;
    if (!mounted) return;
    setState(() {
      _frontPreviewBytes = front;
      _backPreviewBytes = back;
    });
  }

  bool _tryApplySharedCardQr(String raw) {
    final parsed = CardFormSheet.parseSharedCardQr(raw);
    if (parsed == null) return false;

    final name = parsed['name'] ?? '';
    final number = parsed['number'] ?? '';
    final rawFmt = parsed['format'] ?? 'AUTO';
    final validFmt = const ['AUTO', 'EAN13', 'CODE128', 'QR'].contains(rawFmt)
        ? rawFmt
        : 'AUTO';
    final rawCat = parsed['category'] ?? '';
    final balance = parsed['balance'] ?? '';
    final presetKey = name.isNotEmpty ? findExactPresetKey(name) : null;
    final preset = presetKey != null ? findCardPreset(presetKey) : null;

    _suppressAutoSuggest = true;
    setState(() {
      if (name.isNotEmpty) {
        _nameCtrl.text = name;
        _nameCtrl.selection = TextSelection.collapsed(offset: name.length);
      }
      _numCtrl.text = number;
      _format = validFmt;
      if (preset != null) {
        _selectedPreset = presetKey!;
        _colorHex = preset.colorHex;
      }
      if (rawCat.isNotEmpty && cardCategories.contains(rawCat)) {
        _category = rawCat;
      } else if (name.isNotEmpty) {
        _category = inferCategoryForName(name);
      }
      if (balance.isNotEmpty) {
        _balanceCtrl.text = balance;
        _showExtras = true;
      }
      _suggestions = [];
    });
    _suppressAutoSuggest = false;
    _updateHint();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          name.isNotEmpty
              ? 'Geteilte Karte erkannt: $name'
              : 'Geteilte Karte erkannt',
        ),
      ),
    );
    return true;
  }

  Future<void> _openLiveScanner() async {
    final result = await Navigator.of(context).push<(String, String)>(
      MaterialPageRoute(builder: (_) => const LiveScannerScreen()),
    );
    if (result == null || !mounted) return;
    if (_tryApplySharedCardQr(result.$1)) return;
    setState(() {
      _numCtrl.text = result.$1;
      _format = result.$2;
    });
    _updateHint();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Code erkannt & eingetragen: ${result.$1}')),
    );
  }

  String _mapMlKitFormat(BarcodeFormat format) {
    switch (format) {
      case BarcodeFormat.qrCode:
        return 'QR';
      case BarcodeFormat.ean13:
        return 'EAN13';
      default:
        return 'CODE128';
    }
  }

  String? _extractCardNumberFromText(String text) {
    final regex = RegExp(r'(?:\d[\s-]*){8,20}');
    for (final match in regex.allMatches(text)) {
      final candidate = match.group(0)!.replaceAll(RegExp(r'[\s-]'), '');
      if (candidate.length >= 8 && candidate.length <= 20) {
        return candidate;
      }
    }
    return null;
  }

  Future<void> _scanImageAndFill(String filePath) async {
    if (kIsWeb) return;

    setState(() => _isScanning = true);
    final inputImage = InputImage.fromFilePath(filePath);
    final barcodeScanner = BarcodeScanner();
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final barcodes = await barcodeScanner.processImage(inputImage);
      for (final barcode in barcodes) {
        final raw = barcode.rawValue?.trim();
        if (raw != null && raw.isNotEmpty) {
          if (!mounted) return;
          if (_tryApplySharedCardQr(raw)) return;
          setState(() {
            _numCtrl.text = raw;
            _format = _mapMlKitFormat(barcode.format);
          });
          _updateHint();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Code erkannt & eingetragen: $raw')),
          );
          return;
        }
      }

      final recognized = await textRecognizer.processImage(inputImage);
      final foundNumber = _extractCardNumberFromText(recognized.text);
      if (!mounted) return;
      if (foundNumber != null) {
        setState(() {
          _numCtrl.text = foundNumber;
          _format = 'AUTO';
        });
        _updateHint();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Nummer per Text erkannt: $foundNumber')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Keine Kartennummer erkannt – Bild wurde trotzdem angehängt.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erkennung fehlgeschlagen: $e')));
      }
    } finally {
      await barcodeScanner.close();
      await textRecognizer.close();
      if (mounted) setState(() => _isScanning = false);
    }
  }

  Future<void> _pickImage(ImageSource source, {required bool isBack}) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 90,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        if (isBack) {
          _backImageBase64 = base64Encode(bytes);
          _backPreviewBytes = bytes;
        } else {
          _imageBase64 = base64Encode(bytes);
          _frontPreviewBytes = bytes;
        }
      });
      if (!isBack || _numCtrl.text.trim().isEmpty) {
        await _scanImageAndFill(file.path);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bild konnte nicht geladen werden: $e')),
        );
      }
    }
  }

  Future<void> _showImageSourceSheet({required bool isBack}) async {
    final colors = AppColors.of(context);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: colors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.photo_camera_outlined,
                  color: accentBlue,
                ),
                title: const Text('Foto aufnehmen'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: accentBlue,
                ),
                title: const Text('Aus Galerie / Screenshot wählen'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source != null) {
      await _pickImage(source, isBack: isBack);
    }
  }

  String _normalizeOfferUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final withScheme =
        (trimmed.startsWith('http://') || trimmed.startsWith('https://'))
        ? trimmed
        : 'https://$trimmed';
    final uri = BackupValidator.parseSafeBrochureUri(withScheme);
    return uri?.toString() ?? '';
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    final num = _numCtrl.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte einen Kartennamen eingeben.')),
      );
      return;
    }
    if (num.isEmpty && _imageBase64.isEmpty && _backImageBase64.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bitte Kartennummer eingeben oder ein Foto/Screenshot auswählen.',
          ),
        ),
      );
      return;
    }

    final rawOfferUrl = _offerUrlCtrl.text.trim();
    final normalizedOfferUrl = _normalizeOfferUrl(rawOfferUrl);
    if (rawOfferUrl.isNotEmpty && normalizedOfferUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bitte eine gültige Angebots-URL (https://...) eingeben.',
          ),
        ),
      );
      return;
    }

    var finalFormat = num.isEmpty
        ? 'IMAGE'
        : (_format == 'AUTO' ? detectBarcodeFormat(num).$1 : _format);

    if (finalFormat == 'EAN13') {
      final digits = num.replaceAll(RegExp(r'\D'), '');
      if (digits.length != 12 && digits.length != 13) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'EAN-13 benötigt 12 oder 13 Ziffern – auf CODE128 umgestellt oder korrigieren.',
            ),
          ),
        );
        return;
      }
      if (digits.length == 13 && !isValidEan13Checksum(digits)) {
        finalFormat = 'CODE128';
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'EAN-13-Prüfziffer ungültig – als CODE128 gespeichert.',
            ),
          ),
        );
      }
    }

    HapticFeedback.mediumImpact();

    Navigator.of(context).pop(
      LoyaltyCard(
        id: widget.existing?.id ?? widget.nextId,
        name: name,
        number: num,
        format: finalFormat,
        colorHex: _colorHex,
        imageBase64: _imageBase64,
        backImageBase64: _backImageBase64,
        isFavorite: widget.existing?.isFavorite ?? false,
        lastUsedAt: widget.existing?.lastUsedAt,
        usageCount: widget.existing?.usageCount ?? 0,
        note: _noteCtrl.text.trim(),
        expiresAt: _expiresAt,
        category: _category,
        balance: _balanceCtrl.text.trim(),
        offerUrl: normalizedOfferUrl,
        receipts: widget.existing?.receipts ?? const [],
      ),
    );
  }

  InputDecoration _modernDecoration(
    AppColors colors, {
    required String label,
    String? hint,
    IconData? icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: colors.textMuted, fontSize: 13),
      hintStyle: TextStyle(
        color: colors.textMuted.withValues(alpha: 0.65),
        fontSize: 13,
      ),
      prefixIcon: icon != null
          ? Icon(icon, size: 19, color: colors.textMuted)
          : null,
      filled: true,
      fillColor: colors.bgMain,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: colors.borderSubtle.withValues(alpha: 0.45),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: colors.borderSubtle.withValues(alpha: 0.45),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: accentBlue, width: 1.4),
      ),
    );
  }

  Widget _sectionCard(
    AppColors colors, {
    required List<Widget> children,
    String? title,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.bgElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderSubtle.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 10),
          ],
          ...children,
        ],
      ),
    );
  }

  Widget _buildImageTile(
    AppColors colors, {
    required String label,
    required Uint8List? bytes,
    required bool isBack,
    required VoidCallback onClear,
  }) {
    return Expanded(
      child: InkWell(
        onTap: _isScanning ? null : () => _showImageSourceSheet(isBack: isBack),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 82,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colors.bgMain,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: bytes != null
                  ? accentBlue.withValues(alpha: 0.6)
                  : colors.borderSubtle.withValues(alpha: 0.55),
            ),
          ),
          child: bytes != null
              ? Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        bytes,
                        width: 52,
                        height: 64,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Tippen zum Ändern',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: onClear,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: dangerRed,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Entfernen',
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isBack
                          ? Icons.flip_to_back_outlined
                          : Icons.add_photo_alternate_outlined,
                      color: colors.textMuted,
                      size: 22,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      label,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Kamera / Galerie',
                      style: TextStyle(color: colors.textMuted, fontSize: 10),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final presetItems = ['– Eigene Karte –', ...cardPresets.keys];
    final previewFront = _frontPreviewBytes;
    final previewBack = _backPreviewBytes;
    final previewColor = parseHex(_colorHex);
    final previewFg = isDarkColor(previewColor)
        ? Colors.white
        : const Color(0xFF111827);
    final displayName = _nameCtrl.text.trim().isEmpty
        ? 'Neue Karte'
        : _nameCtrl.text.trim();
    final extrasCount = [
      _balanceCtrl.text.trim().isNotEmpty,
      _noteCtrl.text.trim().isNotEmpty,
      _offerUrlCtrl.text.trim().isNotEmpty,
      _expiresAt != null,
    ].where((e) => e).length;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: colors.borderSubtle,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing == null
                          ? 'Neue Karte'
                          : 'Karte bearbeiten',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: colors.textMuted),
                    tooltip: 'Schließen',
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: previewColor,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          BrandBadge(
                            name: displayName,
                            colorHex: _colorHex,
                            size: 46,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: previewFg,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  _category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: previewFg.withValues(alpha: 0.85),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: _openLiveScanner,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.black.withValues(
                                alpha: 0.28,
                              ),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(
                              Icons.qr_code_scanner_rounded,
                              size: 17,
                            ),
                            label: const Text(
                              'Scannen',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _sectionCard(
                      colors,
                      title: 'KARTE',
                      children: [
                        TextField(
                          controller: _nameCtrl,
                          decoration: _modernDecoration(
                            colors,
                            label: 'Kartenname',
                            hint: 'z. B. REWE, dm, Obi...',
                            icon: Icons.credit_card_outlined,
                          ),
                        ),
                        if (_suggestions.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: _suggestions.map((key) {
                              final preset = cardPresets[key]!;
                              return ActionChip(
                                avatar: BrandBadge(
                                  name: key,
                                  colorHex: preset.colorHex,
                                  size: 20,
                                ),
                                label: Text(
                                  key,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                backgroundColor: colors.bgMain,
                                side: BorderSide(
                                  color: parseHex(preset.colorHex)
                                      .withValues(alpha: 0.65),
                                ),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _applyPreset(key),
                              );
                            }).toList(),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _selectedPreset,
                                isExpanded: true,
                                dropdownColor: colors.bgElevated,
                                decoration: _modernDecoration(
                                  colors,
                                  label: 'Vorlage',
                                ),
                                items: presetItems
                                    .map(
                                      (p) => DropdownMenuItem(
                                        value: p,
                                        child: Text(
                                          p,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (val) {
                                  if (val == null) return;
                                  if (cardPresets.containsKey(val)) {
                                    _applyPreset(val);
                                  } else {
                                    setState(() => _selectedPreset = val);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: cardCategories.contains(_category)
                                    ? _category
                                    : 'Sonstiges',
                                isExpanded: true,
                                dropdownColor: colors.bgElevated,
                                decoration: _modernDecoration(
                                  colors,
                                  label: 'Kategorie',
                                ),
                                items: cardCategories
                                    .map(
                                      (c) => DropdownMenuItem(
                                        value: c,
                                        child: Text(
                                          c,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setState(() => _category = val);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _sectionCard(
                      colors,
                      title: 'CODE',
                      children: [
                        if (_clipboardCandidate != null &&
                            _numCtrl.text.trim().isEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: accentBlue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: accentBlue.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.content_paste_rounded,
                                  size: 16,
                                  color: accentBlue,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Erkannt: $_clipboardCandidate',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      _applyCardNumber(_clipboardCandidate!),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                  ),
                                  child: const Text('Übernehmen'),
                                ),
                                IconButton(
                                  onPressed: () => setState(
                                    () => _clipboardCandidate = null,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: colors.textMuted,
                                  ),
                                  tooltip: 'Ausblenden',
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: _numCtrl,
                                focusNode: _numFocusNode,
                                decoration:
                                    _modernDecoration(
                                      colors,
                                      label: 'Kartennummer',
                                      hint: 'Optional bei Foto',
                                      icon: Icons.numbers_rounded,
                                    ).copyWith(
                                      suffixIcon: IconButton(
                                        onPressed: _pasteFromClipboard,
                                        tooltip: 'Aus Zwischenablage einfügen',
                                        icon: Icon(
                                          Icons.content_paste_rounded,
                                          size: 18,
                                          color: colors.textMuted,
                                        ),
                                      ),
                                    ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: DropdownButtonFormField<String>(
                                initialValue: _format,
                                isExpanded: true,
                                dropdownColor: colors.bgElevated,
                                decoration: _modernDecoration(
                                  colors,
                                  label: 'Format',
                                ),
                                items: const ['AUTO', 'EAN13', 'CODE128', 'QR']
                                    .map(
                                      (f) => DropdownMenuItem(
                                        value: f,
                                        child: Text(
                                          f,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (val) {
                                  if (val == null) return;
                                  setState(() => _format = val);
                                  _updateHint();
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _detectHint,
                          style: TextStyle(
                            color: _numCtrl.text.trim().isEmpty
                                ? colors.textMuted
                                : colors.highlightBlue,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              Icons.shield_outlined,
                              size: 13,
                              color: colors.textMuted,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                'Screenshot gesperrt? Kartennummer kopieren & einfügen – Barcode wird automatisch erzeugt.',
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _sectionCard(
                      colors,
                      title: 'FOTOS (OPTIONAL)',
                      children: [
                        Row(
                          children: [
                            _buildImageTile(
                              colors,
                              label: 'Vorderseite',
                              bytes: previewFront,
                              isBack: false,
                              onClear: () => setState(() {
                                _imageBase64 = '';
                                _frontPreviewBytes = null;
                              }),
                            ),
                            const SizedBox(width: 10),
                            _buildImageTile(
                              colors,
                              label: 'Rückseite',
                              bytes: previewBack,
                              isBack: true,
                              onClear: () => setState(() {
                                _backImageBase64 = '';
                                _backPreviewBytes = null;
                              }),
                            ),
                          ],
                        ),
                        if (_isScanning)
                          const Padding(
                            padding: EdgeInsets.only(top: 10),
                            child: LinearProgressIndicator(),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _sectionCard(
                      colors,
                      title: 'KARTENFARBE',
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: colorPalette.map((hex) {
                            final selected =
                                _colorHex.toUpperCase() == hex.toUpperCase();
                            final c = parseHex(hex);
                            return GestureDetector(
                              onTap: () => setState(() => _colorHex = hex),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: c,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selected
                                        ? colors.textPrimary
                                        : Colors.transparent,
                                    width: 2.5,
                                  ),
                                ),
                                child: selected
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: isDarkColor(c)
                                            ? Colors.white
                                            : const Color(0xFF111827),
                                      )
                                    : null,
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: colors.bgElevated,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: colors.borderSubtle.withValues(alpha: 0.45),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Theme(
                        data: Theme.of(context)
                            .copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          initiallyExpanded: _showExtras,
                          onExpansionChanged: (v) =>
                              setState(() => _showExtras = v),
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 2,
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            14,
                            0,
                            14,
                            14,
                          ),
                          leading: Icon(
                            Icons.tune_rounded,
                            size: 20,
                            color: colors.textMuted,
                          ),
                          title: Text(
                            extrasCount > 0
                                ? 'Weitere Details ($extrasCount aktiv)'
                                : 'Weitere Details (optional)',
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'Guthaben, Ablaufdatum, Notiz, Angebots-Link',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                          children: [
                            TextField(
                              controller: _balanceCtrl,
                              decoration: _modernDecoration(
                                colors,
                                label: 'Guthaben',
                                hint: 'z. B. 25,00 €',
                                icon: Icons.account_balance_wallet_outlined,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: _pickExpiryDate,
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 13,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.bgMain,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: colors.borderSubtle.withValues(
                                            alpha: 0.45,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.event_outlined,
                                            size: 19,
                                            color: colors.textMuted,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              _expiresAt == null
                                                  ? 'Ablaufdatum wählen'
                                                  : 'Gültig bis ${formatDateDe(_expiresAt!)}',
                                              style: TextStyle(
                                                color: _expiresAt == null
                                                    ? colors.textMuted
                                                    : colors.textPrimary,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (_expiresAt != null) ...[
                                  const SizedBox(width: 6),
                                  IconButton(
                                    onPressed: () =>
                                        setState(() => _expiresAt = null),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      color: dangerRed,
                                      size: 20,
                                    ),
                                    tooltip: 'Ablaufdatum entfernen',
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _offerUrlCtrl,
                              keyboardType: TextInputType.url,
                              decoration: _modernDecoration(
                                colors,
                                label: 'Eigener Angebots-Link (optional)',
                                hint: 'https://www.markt.de/angebote',
                                icon: Icons.link_rounded,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _noteCtrl,
                              maxLines: 2,
                              minLines: 1,
                              decoration: _modernDecoration(
                                colors,
                                label: 'Notiz',
                                hint: 'z. B. PIN oder Kundennummer',
                                icon: Icons.sticky_note_2_outlined,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: BoxDecoration(
                color: colors.bgSurface,
                border: Border(
                  top: BorderSide(
                    color: colors.borderSubtle.withValues(alpha: 0.5),
                  ),
                ),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check_rounded, size: 20),
                  label: Text(
                    widget.existing == null
                        ? 'Karte speichern'
                        : 'Änderungen speichern',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accentBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
