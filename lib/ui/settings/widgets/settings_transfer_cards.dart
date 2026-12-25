import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/widgets/settings_disclosure.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class ConfigFilesCard extends StatelessWidget {
  const ConfigFilesCard({super.key, required this.settings});

  final AppSettingsStore settings;

  @override
  Widget build(BuildContext context) {
    final config = settings.config!;
    final libraryError = context.select<LibraryStore, Object?>(
      (store) => store.storageError,
    );
    return ListenableBuilder(
      listenable: config,
      builder: (context, _) => SettingsDisclosure(
        key: const ValueKey('app-files'),
        title: 'файлы приложения',
        subtitle: config.saveError != null
            ? 'не удалось сохранить настройки'
            : libraryError != null
            ? 'ошибка хранения библиотеки'
            : config.files.isVirtual
            ? 'постоянное хранилище браузера'
            : 'настройки, библиотека и темы',
        icon: AppIcons.gear,
        warning: config.saveError != null || libraryError != null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsFilePath(
              label: 'настройки',
              path: config.configPath,
              isVirtual: config.files.isVirtual,
            ),
            const SizedBox(height: 8),
            SettingsFilePath(
              label: 'копия перед импортом',
              path: config.backupPath,
              isVirtual: config.files.isVirtual,
            ),
            const SizedBox(height: 8),
            SettingsFilePath(
              label: 'папка библиотеки',
              path: config.files.pathFor('library'),
              isDirectory: true,
              isVirtual: config.files.isVirtual,
            ),
            if (libraryError != null) ...[
              const SizedBox(height: 8),
              Text(
                'ошибка библиотеки: $libraryError',
                style: preferenceHintStyle.copyWith(color: AppColors.danger),
              ),
            ],
            if (settings.themeRepository case final repository?) ...[
              const SizedBox(height: 8),
              SettingsFilePath(
                label: 'папка тем',
                path: repository.directory,
                isDirectory: true,
                isVirtual: repository.files.isVirtual,
              ),
            ],
            const SizedBox(height: 12),
            Text(
              config.files.isVirtual
                  ? 'эти файлы находятся в браузере. для переноса используйте экспорт настроек или резервную копию.'
                  : 'config.json.bak содержит настройки до последнего импорта. темы хранятся отдельно в папке themes.',
              style: preferenceHintStyle,
            ),
            if (config.saveError case final error?) ...[
              const SizedBox(height: 10),
              Text(
                'ошибка записи: $error',
                style: preferenceHintStyle.copyWith(color: AppColors.danger),
              ),
            ],
            if (config.recoveryMessage case final message?) ...[
              const SizedBox(height: 8),
              Text(message.toLowerCase(), style: preferenceHintStyle),
            ],
          ],
        ),
      ),
    );
  }
}

class TransferCard extends StatelessWidget {
  const TransferCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.hint,
    required this.icon,
    required this.busy,
    required this.exportLabel,
    required this.importLabel,
    required this.exportKey,
    required this.importKey,
    required this.onExport,
    required this.onImport,
    this.primary = false,
  });

  final String title;
  final String subtitle;
  final String hint;
  final String exportLabel;
  final String importLabel;
  final String exportKey;
  final String importKey;
  final IconData icon;
  final bool busy;
  final bool primary;
  final VoidCallback onExport;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    title: title,
    subtitle: subtitle,
    icon: icon,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(hint, style: preferenceHintStyle),
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            if (primary)
              FilledButton.icon(
                key: ValueKey(exportKey),
                onPressed: busy ? null : onExport,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.text,
                  foregroundColor: AppColors.background,
                ),
                icon: const AppIcon(AppIcons.arrowSquareOut, size: 16),
                label: Text(exportLabel),
              )
            else
              OutlinedButton.icon(
                key: ValueKey(exportKey),
                onPressed: busy ? null : onExport,
                icon: const AppIcon(AppIcons.arrowSquareOut, size: 16),
                label: Text(exportLabel),
              ),
            TextButton.icon(
              key: ValueKey(importKey),
              onPressed: busy ? null : onImport,
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const AppIcon(AppIcons.arrowClockwise, size: 16),
              label: Text(importLabel),
            ),
          ],
        ),
      ],
    ),
  );
}
