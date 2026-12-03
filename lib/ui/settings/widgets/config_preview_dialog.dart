import 'package:anishka/data/storage/app_backup_service.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class ConfigPreviewDialog extends StatelessWidget {
  const ConfigPreviewDialog({super.key, required this.preview});

  final AppConfigPreview preview;

  @override
  Widget build(BuildContext context) {
    final appearance = preview.settings['appearance'] as Map<String, dynamic>;
    final playback = preview.settings['playback'] as Map<String, dynamic>;
    final knownTheme = context
        .read<AppSettingsStore>()
        .themes
        .where((theme) => theme.id == appearance['themeId'])
        .firstOrNull;
    final importedTheme = (appearance['customThemes'] as List?)
        ?.whereType<Map>()
        .where((theme) => theme['id'] == appearance['themeId'])
        .firstOrNull;
    final themeName =
        (knownTheme?.name ??
                importedTheme?['name'] as String? ??
                'тема из файла')
            .toLowerCase();
    final themeAvailable = knownTheme != null || importedTheme != null;

    return AlertDialog(
      title: const Text('загрузка настроек'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${preview.version == 1 ? 'сохранены' : 'изменены'} ${MaterialLocalizations.of(context).formatMediumDate(preview.exportedAt.toLocal())}',
                style: preferenceHintStyle,
              ),
              const SizedBox(height: 16),
              for (final item in [
                (
                  'оформление',
                  '$themeName · ${appearance['view'] == 'list' ? 'список' : 'сетка'}',
                ),
                if (preview.version == 1)
                  ('пользовательские темы', '${preview.customThemeCount}'),
                (
                  'плеер',
                  '${VideoQualityPreference.fromStorage(playback['quality']).label} · ${(playback['volume'] as num).round()}%',
                ),
                ('озвучки', 'часто выбранные поднимаются выше'),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(flex: 4, child: Text(item.$1)),
                      const SizedBox(width: 12),
                      Flexible(
                        flex: 6,
                        child: Text(
                          item.$2,
                          textAlign: TextAlign.right,
                          style: preferenceHintStyle,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                'текущие настройки сохранятся в резервной копии. '
                'при ошибке загрузки они восстановятся автоматически.',
                style: preferenceHintStyle,
              ),
              if (!themeAvailable)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'выбранная тема не установлена. сначала добавьте её в разделе «темы».',
                    style: preferenceHintStyle.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('отмена'),
        ),
        FilledButton(
          onPressed: themeAvailable ? () => Navigator.pop(context, true) : null,
          child: const Text('загрузить настройки'),
        ),
      ],
    );
  }
}
