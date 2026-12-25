import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../data/backup_crypto.dart';
import '../data/backup_validator.dart';
import '../theme/app_colors.dart';

class BackupSheet extends StatefulWidget {
  final int cardCount;
  final String exportJson;
  final int embeddedImages;
  final Future<bool> Function(String text, String successMsg) onCopy;
  final Future<({bool ok, String message})> Function(
    String rawText, {
    required bool replace,
    String? password,
  })
  onImport;

  const BackupSheet({
    super.key,
    required this.cardCount,
    required this.exportJson,
    required this.embeddedImages,
    required this.onCopy,
    required this.onImport,
  });

  @override
  State<BackupSheet> createState() => _BackupSheetState();
}

class _BackupSheetState extends State<BackupSheet> {
  final TextEditingController _exportPasswordCtrl = TextEditingController();
  final TextEditingController _importCtrl = TextEditingController();
  final TextEditingController _importPasswordCtrl = TextEditingController();
  bool _obscureExportPw = true;
  bool _obscureImportPw = true;
  bool _isBusy = false;
  bool _importLooksEncrypted = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void dispose() {
    _exportPasswordCtrl.dispose();
    _importCtrl.dispose();
    _importPasswordCtrl.dispose();
    super.dispose();
  }

  void _setStatus(String message, {required bool isError}) {
    if (!mounted) return;
    setState(() {
      _statusMessage = message;
      _statusIsError = isError;
    });
  }

  Future<void> _copyExport({required bool asBase64}) async {
    if (_isBusy) return;
    final pw = _exportPasswordCtrl.text;
    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });
    try {
      final payload = pw.isNotEmpty
          ? await BackupCrypto.encryptPayload(widget.exportJson, pw)
          : widget.exportJson;
      final output = asBase64 ? base64Encode(utf8.encode(payload)) : payload;
      final label = pw.isNotEmpty
          ? (asBase64
                ? 'Verschlüsseltes Backup-Paket kopiert'
                : 'Verschlüsseltes Backup-JSON kopiert')
          : (asBase64
                ? 'Kompaktes Backup-Paket kopiert'
                : 'Backup-JSON in Zwischenablage kopiert');
      final copied = await widget.onCopy(output, label);
      _setStatus(
        copied ? label : 'Kopieren in die Zwischenablage fehlgeschlagen.',
        isError: !copied,
      );
    } on FormatException catch (e) {
      _setStatus(e.message, isError: true);
    } catch (_) {
      _setStatus('Backup konnte nicht erstellt werden.', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _runImport({required bool replace}) async {
    if (_isBusy) return;
    if (_importCtrl.text.trim().isEmpty) {
      _setStatus('Bitte zuerst ein Backup einfügen.', isError: true);
      return;
    }

    if (replace && widget.cardCount > 0) {
      final colors = AppColors.of(context);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: colors.bgSurface,
          title: const Text('Alle Karten ersetzen?'),
          content: Text(
            'Alle ${widget.cardCount} vorhandenen Karten (inkl. Fotos & Kassenbons) werden unwiderruflich durch das Backup ersetzt.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: dangerRed,
                foregroundColor: Colors.white,
              ),
              child: const Text('Alle ersetzen'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });
    try {
      final result = await widget.onImport(
        _importCtrl.text,
        replace: replace,
        password: _importPasswordCtrl.text,
      );
      if (!mounted) return;
      if (result.ok) {
        Navigator.pop(context);
      } else {
        _setStatus(result.message, isError: true);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final embeddedInfo = widget.embeddedImages > 0
        ? ' (inkl. ${widget.embeddedImages} eingebetteter Bilder)'
        : '';

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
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
              'Sichere alle ${widget.cardCount} Karten$embeddedInfo als JSON (v${BackupValidator.supportedSchemaVersion}) oder kompaktes Paket für Handy & Web.',
              style: TextStyle(color: colors.textMuted, fontSize: 13),
            ),
            if (widget.exportJson.length > 500 * 1024) ...[
              const SizedBox(height: 8),
              Text(
                'Hinweis: Backup ist ca. ${(widget.exportJson.length / 1024).round()} KB groß (eingebettete Fotos). Manche Android-Zwischenablagen kürzen sehr große Texte.',
                style: TextStyle(
                  color: Colors.amber.shade700,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: (_statusIsError ? dangerRed : successGreen).withValues(
                    alpha: 0.14,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (_statusIsError ? dangerRed : successGreen)
                        .withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _statusIsError
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 18,
                      color: _statusIsError ? dangerRed : successGreen,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _statusIsError ? dangerRed : successGreen,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _exportPasswordCtrl,
              obscureText: _obscureExportPw,
              decoration: InputDecoration(
                labelText: 'Export-Passwort (optional, AES-256)',
                hintText: 'Leer lassen für unverschlüsselten Export',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                suffixIcon: IconButton(
                  tooltip: _obscureExportPw
                      ? 'Passwort anzeigen'
                      : 'Passwort verbergen',
                  onPressed: () =>
                      setState(() => _obscureExportPw = !_obscureExportPw),
                  icon: Icon(
                    _obscureExportPw
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                  ),
                ),
                filled: true,
                fillColor: colors.bgMain,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isBusy
                        ? null
                        : () => _copyExport(asBase64: false),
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
                    onPressed: _isBusy
                        ? null
                        : () => _copyExport(asBase64: true),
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
              controller: _importCtrl,
              maxLines: 5,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
              onChanged: (v) {
                final enc = BackupCrypto.looksLikeEncryptedBackup(v);
                if (enc != _importLooksEncrypted || _statusMessage != null) {
                  setState(() {
                    _importLooksEncrypted = enc;
                    _statusMessage = null;
                  });
                }
              },
              decoration: InputDecoration(
                hintText: 'JSON-Backup oder Paket hier einfügen...',
                filled: true,
                fillColor: colors.bgMain,
                border: const OutlineInputBorder(),
              ),
            ),
            if (_importLooksEncrypted) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _importPasswordCtrl,
                obscureText: _obscureImportPw,
                decoration: InputDecoration(
                  labelText: 'Backup-Passwort zum Entschlüsseln',
                  prefixIcon: const Icon(Icons.key_rounded, size: 19),
                  suffixIcon: IconButton(
                    tooltip: _obscureImportPw
                        ? 'Passwort anzeigen'
                        : 'Passwort verbergen',
                    onPressed: () =>
                        setState(() => _obscureImportPw = !_obscureImportPw),
                    icon: Icon(
                      _obscureImportPw
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 19,
                    ),
                  ),
                  filled: true,
                  fillColor: colors.bgMain,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
            if (_isBusy) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isBusy
                        ? null
                        : () => _runImport(replace: false),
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
                    onPressed: _isBusy ? null : () => _runImport(replace: true),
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
    );
  }
}
