import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/widgets/settings_disclosure.dart';
import 'package:anishka/ui/settings/widgets/settings_transfer_cards.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class LibraryTab extends StatelessWidget {
  const LibraryTab({
    super.key,
    required this.busy,
    required this.onExport,
    required this.onImport,
  });

  final bool busy;
  final VoidCallback onExport, onImport;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryStore>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (library.storageError case final error?)
          Text(
            'ошибка хранения библиотеки: $error',
            style: preferenceHintStyle.copyWith(color: AppColors.danger),
          ),
        PreferenceCard(
          title: 'мои списки',
          icon: AppIcons.bookmark,
          child: _CollectionCounts(library),
        ),
        PreferenceCard(
          title: 'история просмотра',
          icon: AppIcons.clockCounterClockwise,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (final (label, value) in [
                ('аниме с прогрессом', library.progressCount),
                ('просмотрено серий', library.watchedEpisodeCount),
                ('записей аниме', library.recordCount),
              ])
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    Text(
                      formatNumber(value),
                      style: preferenceValueStyle.copyWith(fontSize: 15),
                    ),
                  ],
                ),
              Divider(height: 1, color: AppColors.border),
              Text(
                'запись создаётся при открытии карточки. серия отмечается просмотренной в конце или при переходе на другую серию этого аниме. отметки общие для всех озвучек.',
                style: preferenceHintStyle,
              ),
            ],
          ),
        ),
        TransferCard(
          title: 'резервная копия',
          subtitle: 'списки, прогресс, настройки и пользовательские темы',
          hint: 'при восстановлении можно объединить списки и прогресс или заменить их. пользовательские js-пакеты и решения о доверии в копию не входят.',
          icon: AppIcons.arrowCounterClockwise,
          busy: busy,
          primary: true,
          exportLabel: 'сохранить копию',
          importLabel: 'восстановить из файла',
          exportKey: 'backup-export',
          importKey: 'backup-import',
          onExport: onExport,
          onImport: onImport,
        ),
        if (library.paths case final paths?)
          SettingsDisclosure(
            key: const ValueKey('library-files'),
            title: 'файлы библиотеки',
            subtitle: paths.isVirtual
                ? 'постоянное хранилище браузера'
                : 'папки списков и записей аниме',
            icon: AppIcons.list,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                SettingsFilePath(
                  label: 'папка библиотеки',
                  path: paths.directory,
                  isDirectory: true,
                  isVirtual: paths.isVirtual,
                ),
                SettingsFilePath(
                  label: 'записи аниме и прогресс',
                  path: paths.anime,
                  isDirectory: true,
                  isVirtual: paths.isVirtual,
                ),
                Text(
                  'в списках хранятся только id shikimori. у каждого аниме свой json-файл с сериями, позицией и озвучкой. удаление из списков сохраняет прогресс.',
                  style: preferenceHintStyle,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CollectionCounts extends StatelessWidget {
  const _CollectionCounts(this.library);
  final LibraryStore library;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = switch (constraints.maxWidth / scale) {
        >= 660 => 4,
        >= 260 => 2,
        _ => 1,
      };
      const gap = 8.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (label, count, icon, color) in [
            (
              'избранное',
              library.countFavorites(),
              AppIcons.heart,
              AppColors.favorite,
            ),
            for (final (status, icon, color) in [
              (CollectionStatus.watching, AppIcons.eye, AppColors.watching),
              (
                CollectionStatus.completed,
                AppIcons.checkCircle,
                AppColors.completed,
              ),
              (
                CollectionStatus.planned,
                AppIcons.bookmarkSimple,
                AppColors.planned,
              ),
            ])
              (status.label, library.countStatus(status), icon, color),
          ])
            Container(
              width: width,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .075),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      AppIcon(icon, color: color, size: 17),
                      Expanded(
                        child: Text(
                          label,
                          style: preferenceHintStyle.copyWith(
                            color: AppColors.textSoft,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    formatNumber(count),
                    style: preferenceValueStyle.copyWith(fontSize: 22),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}
