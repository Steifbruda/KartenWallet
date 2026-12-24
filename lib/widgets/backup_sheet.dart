import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../data/backup_crypto.dart';
import '../data/backup_validator.dart';
import '../theme/app_colors.dart';

class BackupSheet extends StatefulWidget {
  final int cardCount;
  final String exportJson;
  final int embeddedImages;
  final Future<void> Function(String text, String successMsg) onCopy;
  final Future<bool> Function(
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

  @override
  void dispose() {
    _exportPasswordCtrl.dispose();
    _importCtrl.dispose();
    _importPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _copyExport({required bool asBase64}) async {
    if (_isBusy) return;
    final pw = _exportPasswordCtrl.text;
    setState(() => _isBusy = true);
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
      await widget.onCopy(output, label);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _runImport({required bool replace}) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final ok = await widget.onImport(
        _importCtrl.text,
        replace: replace,
        password: _importPasswordCtrl.text,
      );
      if (ok && mounted) Navigator.pop(context);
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
            const SizedBox(height: 12),
            TextField(
              controller: _exportPasswordCtrl,
              obscureText: _obscureExportPw,
              decoration: InputDecoration(
                labelText: 'Export-Passwort (optional, AES-256)',
                hintText: 'Leer lassen für unverschlüsselten Export',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                suffixIcon: IconButton(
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
                final enc = BackupCrypto.isEncryptedBackup(v);
                if (enc != _importLooksEncrypted) {
                  setState(() => _importLooksEncrypted = enc);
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
