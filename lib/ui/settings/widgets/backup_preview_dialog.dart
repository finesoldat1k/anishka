import 'package:anishka/data/storage/app_backup_service.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/models/backup_import_mode.dart';
import 'package:material_ui/material_ui.dart';

export 'package:anishka/ui/settings/models/backup_import_mode.dart';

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
