import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/card_image_store.dart';
import '../models/receipt_entry.dart';
import '../services/platform_bridge.dart';
import '../theme/app_colors.dart';
import 'barcode_utils.dart';

class ReceiptsSheet extends StatefulWidget {
  final String cardName;
  final List<ReceiptEntry> initialReceipts;
  final ValueChanged<List<ReceiptEntry>> onChanged;
  final Future<void> Function(Future<void> Function() action)?
  runExternalAction;

  const ReceiptsSheet({
    super.key,
    required this.cardName,
    required this.initialReceipts,
    required this.onChanged,
    this.runExternalAction,
  });

  @override
  State<ReceiptsSheet> createState() => _ReceiptsSheetState();
}

class _ReceiptsSheetState extends State<ReceiptsSheet> {
  final ImagePicker _picker = ImagePicker();
  late List<ReceiptEntry> _receipts;
  bool _isSaving = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _receipts = [...widget.initialReceipts]
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  void _setStatus(String message, {bool isError = true}) {
    if (!mounted) return;
    setState(() {
      _statusMessage = message;
      _statusIsError = isError;
    });
  }

  Future<XFile?> _pickWithLockSuppression(ImageSource source) async {
    XFile? picked;
    final runner = widget.runExternalAction;
    if (runner != null) {
      await runner(() async {
        picked = await _picker.pickImage(
          source: source,
          maxWidth: 1600,
          imageQuality: 82,
        );
      });
    } else {
      picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 82,
      );
    }
    return picked;
  }

  Future<void> _addReceipt(ImageSource source) async {
    setState(() => _statusMessage = null);
    try {
      final picked = await _pickWithLockSuppression(source);
      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      final colors = AppColors.of(context);
      final titleCtrl = TextEditingController(
        text: 'Kassenbon ${widget.cardName}',
      );
      final amountCtrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: colors.bgSurface,
          title: const Text('Kassenbon speichern'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Bezeichnung',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Betrag (optional)',
                    hintText: 'z. B. 42,90 €',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentBlue,
                foregroundColor: Colors.white,
              ),
              child: const Text('Speichern'),
            ),
          ],
        ),
      );
      final title = titleCtrl.text.trim();
      final amount = amountCtrl.text.trim();
      titleCtrl.dispose();
      amountCtrl.dispose();
      if (confirmed != true || !mounted) return;

      setState(() => _isSaving = true);
      final imageRef = kIsWeb
          ? base64Encode(bytes)
          : await CardImageStore.instance.saveBytes(
              bytes,
              tag: 'receipt_${widget.cardName}',
            );

      final entry = ReceiptEntry(
        id: ReceiptEntry.generateId(),
        title: title.isEmpty ? 'Kassenbon' : title,
        date: DateTime.now(),
        amount: amount,
        imageRef: imageRef,
      );

      if (!mounted) return;
      setState(() {
        _receipts.insert(0, entry);
        _isSaving = false;
      });
      widget.onChanged(List<ReceiptEntry>.unmodifiable(_receipts));
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _setStatus('Kassenbon konnte nicht geladen werden.');
    }
  }

  Future<void> _openReceiptPreview(ReceiptEntry entry) async {
    setState(() => _statusMessage = null);
    final bytes = await CardImageStore.instance.loadBytes(entry.imageRef);
    if (!mounted) return;
    if (bytes == null) {
      _setStatus('Bilddatei für „${entry.title}“ nicht gefunden.');
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(entry.title),
          ),
          body: InteractiveViewer(
            maxScale: 5,
            child: Center(child: Image.memory(Uint8List.fromList(bytes))),
          ),
        ),
      ),
    );
  }

  Future<void> _deleteReceipt(ReceiptEntry entry) async {
    final colors = AppColors.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.bgSurface,
        title: const Text('Kassenbon löschen?'),
        content: Text('„${entry.title}“ wirklich dauerhaft löschen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: dangerRed),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _receipts.removeWhere((r) => r.id == entry.id);
      _statusMessage = null;
    });
    if (!kIsWeb) {
      await CardImageStore.instance.deleteRef(entry.imageRef);
    }
    widget.onChanged(List<ReceiptEntry>.unmodifiable(_receipts));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Kassenbon-Archiv · ${widget.cardName}',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Schließen',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (PlatformBridge.isMobile)
                  FilledButton.icon(
                    onPressed: _isSaving
                        ? null
                        : () => _addReceipt(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('Foto aufnehmen'),
                  ),
                OutlinedButton.icon(
                  onPressed: _isSaving
                      ? null
                      : () => _addReceipt(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Aus Galerie'),
                ),
              ],
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: (_statusIsError ? dangerRed : accentBlue).withValues(
                    alpha: 0.14,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (_statusIsError ? dangerRed : accentBlue).withValues(
                      alpha: 0.45,
                    ),
                  ),
                ),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _statusIsError ? dangerRed : accentBlue,
                  ),
                ),
              ),
            ],
            if (_isSaving) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
            const SizedBox(height: 12),
            if (_receipts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  'Noch keine Kassenbons gespeichert. Ideal für Garantie, Umtausch und Ausgaben-Überblick.',
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _receipts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final r = _receipts[i];
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: colors.borderSubtle),
                      ),
                      tileColor: colors.bgSurface,
                      leading: const Icon(
                        Icons.receipt_long_outlined,
                        color: accentBlue,
                      ),
                      title: Text(
                        r.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        [
                          formatDateDe(r.date),
                          if (r.amount.isNotEmpty) r.amount,
                        ].join(' · '),
                      ),
                      trailing: IconButton(
                        tooltip: 'Kassenbon löschen',
                        icon: const Icon(
                          Icons.delete_outline,
                          color: dangerRed,
                        ),
                        onPressed: () => _deleteReceipt(r),
                      ),
                      onTap: () => _openReceiptPreview(r),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
