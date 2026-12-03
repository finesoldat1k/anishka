import 'package:anishka/data/storage/theme_repository.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/widgets/settings_disclosure.dart';
import 'package:material_ui/material_ui.dart';

class ThemeFiles extends StatelessWidget {
  const ThemeFiles({super.key, required this.repository});
  final ThemeRepository repository;

  @override
  Widget build(BuildContext context) {
    final hasWarnings = repository.warnings.isNotEmpty;
    return SettingsDisclosure(
      key: const ValueKey('theme-files'),
      title: 'файлы тем',
      subtitle: hasWarnings
          ? 'не удалось загрузить файлов: ${repository.warnings.length}'
          : 'папка с css-палитрами и обновление списка',
      icon: AppIcons.images,
      warning: hasWarnings,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsFilePath(
            label: 'папка тем',
            path: repository.directory,
            isDirectory: true,
            isVirtual: repository.files.isVirtual,
          ),
          const SizedBox(height: 12),
          Text(
            repository.files.isVirtual
                ? 'css-файлы хранятся в браузере. используйте импорт и экспорт для переноса на другое устройство.'
                : 'добавляйте и редактируйте css-файлы в этой папке. изменения появляются в приложении во время работы.',
            style: preferenceHintStyle,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: repository.reload,
              icon: const AppIcon(AppIcons.arrowClockwise, size: 16),
              label: const Text('обновить список'),
            ),
          ),
          if (hasWarnings) ...[
            const SizedBox(height: 8),
            Text(
              repository.warnings.join('\n').toLowerCase(),
              style: preferenceHintStyle.copyWith(color: AppColors.danger),
            ),
          ],
        ],
      ),
    );
  }
}
