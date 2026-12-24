import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../widgets/app_info_dialogs.dart';

class SettingsTab extends StatelessWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final bool isGridView;
  final VoidCallback onToggleViewMode;
  final String sortLabel;
  final VoidCallback onCycleSortMode;
  final bool appLockEnabled;
  final VoidCallback onToggleAppLock;
  final bool offersFeedEnabled;
  final ValueChanged<bool> onToggleOffersFeed;
  final int cardCount;
  final VoidCallback onOpenBackup;
  final VoidCallback onShowOnboarding;
  final void Function(String url) onOpenUrl;

  const SettingsTab({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.isGridView,
    required this.onToggleViewMode,
    required this.sortLabel,
    required this.onCycleSortMode,
    required this.appLockEnabled,
    required this.onToggleAppLock,
    required this.offersFeedEnabled,
    required this.onToggleOffersFeed,
    required this.cardCount,
    required this.onOpenBackup,
    required this.onShowOnboarding,
    required this.onOpenUrl,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        _sectionHeader('DARSTELLUNG', colors),
        _sectionCard(
          colors,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.palette_outlined,
                        color: accentBlue,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Design',
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto_rounded, size: 16),
                        label: Text('System', style: TextStyle(fontSize: 12)),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode_rounded, size: 16),
                        label: Text('Hell', style: TextStyle(fontSize: 12)),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode_rounded, size: 16),
                        label: Text('Dunkel', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (sel) => onThemeModeChanged(sel.first),
                    showSelectedIcon: false,
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              color: colors.borderSubtle.withValues(alpha: 0.6),
            ),
            SwitchListTile(
              secondary: Icon(
                isGridView
                    ? Icons.grid_view_rounded
                    : Icons.view_agenda_outlined,
                color: accentBlue,
              ),
              title: Text(
                'Kachelansicht',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                isGridView
                    ? 'Karten als Raster anzeigen'
                    : 'Karten als Liste anzeigen',
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              value: isGridView,
              activeThumbColor: accentBlue,
              onChanged: (_) => onToggleViewMode(),
            ),
            Divider(
              height: 1,
              color: colors.borderSubtle.withValues(alpha: 0.6),
            ),
            ListTile(
              leading: const Icon(Icons.swap_vert_rounded, color: accentBlue),
              title: Text(
                'Kartensortierung',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'Aktuell: $sortLabel (tippen zum Wechseln)',
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: colors.textMuted,
              ),
              onTap: onCycleSortMode,
            ),
          ],
        ),
        const SizedBox(height: 18),
        _sectionHeader('SICHERHEIT & DATEN', colors),
        _sectionCard(
          colors,
          children: [
            if (!kIsWeb) ...[
              SwitchListTile(
                secondary: Icon(
                  appLockEnabled ? Icons.lock_rounded : Icons.lock_open_rounded,
                  color: appLockEnabled ? accentBlue : colors.textMuted,
                ),
                title: Text(
                  'App-Sperre',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Fingerabdruck, Gesicht oder Geräte-PIN',
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
                value: appLockEnabled,
                activeThumbColor: accentBlue,
                onChanged: (_) => onToggleAppLock(),
              ),
              Divider(
                height: 1,
                color: colors.borderSubtle.withValues(alpha: 0.6),
              ),
            ],
            SwitchListTile(
              secondary: Icon(
                offersFeedEnabled
                    ? Icons.cloud_sync_outlined
                    : Icons.cloud_off_outlined,
                color: offersFeedEnabled ? accentBlue : colors.textMuted,
              ),
              title: Text(
                'Online-Angebote abrufen',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                offersFeedEnabled
                    ? 'Lädt öffentliche Angebots-Links (offers.json) mit Offline-Cache'
                    : 'Deaktiviert – komplett ohne Hintergrund-Internetabfragen',
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              value: offersFeedEnabled,
              activeThumbColor: accentBlue,
              onChanged: onToggleOffersFeed,
            ),
            Divider(
              height: 1,
              color: colors.borderSubtle.withValues(alpha: 0.6),
            ),
            ListTile(
              leading: const Icon(Icons.backup_outlined, color: accentBlue),
              title: Text(
                'Backup & Übertragung',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '$cardCount Karten sichern oder wiederherstellen',
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: colors.textMuted,
              ),
              onTap: onOpenBackup,
            ),
          ],
        ),
        const SizedBox(height: 18),
        _sectionHeader('ÜBER & RECHTLICHES', colors),
        _sectionCard(
          colors,
          children: [
            ListTile(
              leading: const Icon(
                Icons.info_outline_rounded,
                color: accentBlue,
              ),
              title: Text(
                'Über KartenWallet',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: AppVersionText(
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: colors.textMuted,
              ),
              onTap: () => showAboutSheet(context, onOpenUrl: onOpenUrl),
            ),
            Divider(
              height: 1,
              color: colors.borderSubtle.withValues(alpha: 0.6),
            ),
            ListTile(
              leading: const Icon(
                Icons.privacy_tip_outlined,
                color: accentBlue,
              ),
              title: Text(
                'Datenschutzerklärung',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'Offline-First – keine Datenweitergabe',
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              trailing: Icon(
                Icons.open_in_new_rounded,
                size: 18,
                color: colors.textMuted,
              ),
              onTap: () => onOpenUrl(kPrivacyUrl),
            ),
            Divider(
              height: 1,
              color: colors.borderSubtle.withValues(alpha: 0.6),
            ),
            ListTile(
              leading: const Icon(Icons.bug_report_outlined, color: accentBlue),
              title: Text(
                'Feedback / Bug melden',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'GitHub Issues öffnen',
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              trailing: Icon(
                Icons.open_in_new_rounded,
                size: 18,
                color: colors.textMuted,
              ),
              onTap: () => onOpenUrl(kIssuesUrl),
            ),
            Divider(
              height: 1,
              color: colors.borderSubtle.withValues(alpha: 0.6),
            ),
            ListTile(
              leading: const Icon(
                Icons.help_outline_rounded,
                color: accentBlue,
              ),
              title: Text(
                'Einführung anzeigen',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'Kurze Hinweise zu Scanner & Backup',
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: colors.textMuted,
              ),
              onTap: onShowOnboarding,
            ),
          ],
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, AppColors colors) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Text(
      title,
      style: TextStyle(
        color: colors.textMuted,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    ),
  );

  Widget _sectionCard(AppColors colors, {required List<Widget> children}) =>
      Material(
        color: colors.bgElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.borderSubtle.withValues(alpha: 0.75)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      );
}
