import 'package:material_ui/material_ui.dart';
import '../../app/app_localizations.dart';
import '../../app/app_settings.dart';
import '../../core/models/export_options.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
  });

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: Text(l10n.t('settings'))),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                l10n.t('settingsLanguage'),
                style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'system', label: Text(l10n.t('langSystem'))),
                  ButtonSegment(value: 'vi', label: Text(l10n.t('langVi'))),
                  ButtonSegment(value: 'en', label: Text(l10n.t('langEn'))),
                ],
                selected: {settings.locale?.languageCode ?? 'system'},
                onSelectionChanged: (sel) {
                  final v = sel.first;
                  settings.setLocale(v == 'system' ? null : Locale(v));
                },
              ),
              const SizedBox(height: 24),
              Text(
                l10n.t('settingsTheme'),
                style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              SegmentedButton<ThemeMode>(
                segments: [
                  ButtonSegment(value: ThemeMode.system, label: Text(l10n.t('themeSystem'))),
                  ButtonSegment(value: ThemeMode.light, label: Text(l10n.t('themeLight'))),
                  ButtonSegment(value: ThemeMode.dark, label: Text(l10n.t('themeDark'))),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (sel) => settings.setThemeMode(sel.first),
              ),
              const SizedBox(height: 24),
              Text(
                l10n.t('settingsDefaults'),
                style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 12),
              Text(l10n.t('pdfQuality'), style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              SegmentedButton<PdfQuality>(
                segments: [
                  ButtonSegment(value: PdfQuality.low, label: Text(l10n.t('qualityLow'))),
                  ButtonSegment(value: PdfQuality.medium, label: Text(l10n.t('qualityMedium'))),
                  ButtonSegment(value: PdfQuality.high, label: Text(l10n.t('qualityHigh'))),
                ],
                selected: {settings.defaultQuality},
                onSelectionChanged: (sel) => settings.setDefaultQuality(sel.first),
              ),
              const SizedBox(height: 16),
              Text(l10n.t('paperSize'), style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              SegmentedButton<PaperSizeOption>(
                segments: [
                  ButtonSegment(value: PaperSizeOption.a4, label: Text(l10n.t('paperA4'))),
                  ButtonSegment(value: PaperSizeOption.auto, label: Text(l10n.t('paperAuto'))),
                ],
                selected: {settings.defaultPaperSize},
                onSelectionChanged: (sel) => settings.setDefaultPaperSize(sel.first),
              ),
              const SizedBox(height: 32),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Icon(Icons.verified_user_outlined, color: theme.colorScheme.primary, size: 28),
                      const SizedBox(height: 8),
                      Text(
                        l10n.t('privacyBadge'),
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${l10n.t('versionLabel')} 1.0.0',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
