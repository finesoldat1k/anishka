import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/storage/app_backup_service.dart';
import '../../../core/storage/app_settings_store.dart';
import '../../../core/storage/playback_settings_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_palette.dart';
import '../../../ui/widgets/preference_card.dart';

enum BackupImportMode { merge, replace }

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

class BackupPreviewDialog extends StatelessWidget {
  const BackupPreviewDialog({super.key, required this.preview});

  final BackupPreview preview;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('проверка резервной копии'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'создана ${MaterialLocalizations.of(context).formatMediumDate(preview.exportedAt.toLocal())}',
              style: preferenceHintStyle,
            ),
            const SizedBox(height: 16),
            for (final item in [
              ('смотрю', preview.watchingCount),
              ('просмотрено', preview.completedCount),
              ('в планах', preview.plannedCount),
              ('избранное', preview.favoriteCount),
              ('записи прогресса', preview.progressCount),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(child: Text(item.$1)),
                    Text(
                      '${item.$2}',
                      style: preferenceValueStyle.copyWith(fontSize: 15),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'настройки внешнего вида, плеера, языков и изображений '
              'будут восстановлены из файла. выберите, как поступить '
              'с текущей библиотекой.',
              style: preferenceHintStyle,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('отмена'),
      ),
      OutlinedButton(
        onPressed: () => Navigator.pop(context, BackupImportMode.merge),
        child: const Text('объединить'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, BackupImportMode.replace),
        child: const Text('заменить'),
      ),
    ],
  );
}

class ThemeImportPreviewDialog extends StatefulWidget {
  const ThemeImportPreviewDialog({
    super.key,
    required this.initialName,
    required this.palette,
  });

  final String initialName;
  final ThemePalette palette;

  @override
  State<ThemeImportPreviewDialog> createState() =>
      _ThemeImportPreviewDialogState();
}

class _ThemeImportPreviewDialogState extends State<ThemeImportPreviewDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initialName,
  );
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty || name.length > 48) {
      setState(() => _error = 'введите название длиной до 48 символов');
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final background = Color(palette['background']);
    final surface = Color(palette['surface']);
    final accent = Color(palette['planned']);
    final text = Color(palette['text']);
    final muted = Color(palette['text-muted']);

    return AlertDialog(
      title: const Text('предпросмотр темы'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: muted.withValues(alpha: 0.35)),
                ),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'пример оформления',
                        style: TextStyle(
                          color: text,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'текст, фон и акцент темы',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: accent),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            child: Text(
                              'выбранный элемент',
                              style: TextStyle(color: text, fontSize: 12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final token in ThemePalette.tokens)
                    Tooltip(
                      message:
                          '--$token · ${ThemePalette.cssColor(palette[token]).toLowerCase()}',
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: Color(palette[token]),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.borderStrong),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                autofocus: true,
                maxLength: 48,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: 'название темы',
                  errorText: _error,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('отмена'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('сохранить и применить'),
        ),
      ],
    );
  }
}
