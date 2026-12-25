import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../theme/app_colors.dart';

const String kAppVersionLabel = '1.0.0+17 (Beta)';
const String kPrivacyUrl =
    'https://steifbruda.github.io/KartenWallet/privacy.html';
const String kIssuesUrl = 'https://github.com/Steifbruda/KartenWallet/issues';

Future<PackageInfo>? _cachedPackageInfoFuture;

Future<PackageInfo> _loadPackageInfo() =>
    _cachedPackageInfoFuture ??= PackageInfo.fromPlatform();

String formatAppVersionLabel(PackageInfo? info) {
  if (info == null || info.version.isEmpty) return kAppVersionLabel;
  return info.buildNumber.isNotEmpty
      ? '${info.version}+${info.buildNumber} (Beta)'
      : '${info.version} (Beta)';
}

class AppVersionText extends StatelessWidget {
  final TextStyle? style;

  const AppVersionText({super.key, this.style});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: _loadPackageInfo(),
      builder: (context, snapshot) {
        final label = formatAppVersionLabel(snapshot.data);
        return Text('Version $label · Offline-First', style: style);
      },
    );
  }
}

Future<void> showOnboardingDialog(
  BuildContext context, {
  required void Function(String url) onOpenUrl,
}) async {
  final colors = AppColors.of(context);
  await showDialog<void>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      backgroundColor: colors.bgSurface,
      title: Text(
        'Willkommen bei KartenWallet',
        style: TextStyle(color: colors.textPrimary),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '• Offline-First: Alle Karten, Fotos und Listen bleiben lokal auf deinem Gerät.',
              style: TextStyle(color: colors.textMuted, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            Text(
              '• Scanner: Barcodes und Texte werden direkt auf dem Gerät erkannt.',
              style: TextStyle(color: colors.textMuted, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            Text(
              '• Backup: Erstelle vor Updates regelmäßig ein Backup im Reiter „Einstellungen“ unter „Backup & Übertragung“.',
              style: TextStyle(color: colors.textMuted, fontSize: 13.5),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => onOpenUrl(kPrivacyUrl),
          child: const Text('Datenschutz'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogCtx),
          style: ElevatedButton.styleFrom(
            backgroundColor: accentBlue,
            foregroundColor: Colors.white,
          ),
          child: const Text('Verstanden'),
        ),
      ],
    ),
  );
}

Future<void> showAboutSheet(
  BuildContext context, {
  required void Function(String url) onOpenUrl,
}) async {
  final colors = AppColors.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.bgSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Über KartenWallet',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            AppVersionText(
              style: TextStyle(color: colors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Text(
              'Alle Karten, Fotos und Listen bleiben lokal auf deinem Gerät. Kein Konto, kein Tracking, keine Werbung.',
              style: TextStyle(color: colors.textMuted, fontSize: 13.5),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.bug_report_outlined, color: accentBlue),
              title: Text(
                'Feedback / Bug melden',
                style: TextStyle(color: colors.textPrimary),
              ),
              subtitle: Text(
                'GitHub Issues öffnen',
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                onOpenUrl(kIssuesUrl);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.privacy_tip_outlined,
                color: accentBlue,
              ),
              title: Text(
                'Datenschutzerklärung',
                style: TextStyle(color: colors.textPrimary),
              ),
              subtitle: Text(
                'Online auf GitHub Pages öffnen',
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                onOpenUrl(kPrivacyUrl);
              },
            ),
          ],
        ),
      ),
    ),
  );
}
