import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_package.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/voice_avatar.dart';
import 'package:anishka/ui/settings/widgets/settings_disclosure.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

class SourcesTab extends StatelessWidget {
  const SourcesTab({
    super.key,
    required this.services,
    required this.busy,
    required this.onReload,
    required this.onImport,
    required this.onRemove,
    required this.onResetUsage,
  });

  final AppServices services;
  final bool busy;
  final VoidCallback onReload, onImport;
  final ValueChanged<String> onRemove;
  final VoidCallback? onResetUsage;

  @override
  Widget build(BuildContext context) {
    final packages = services.sourcePackages;
    final usage = services.sourceUsage;
    final warnings = services.sourceWarnings;
    final directory = services.sourceDirectory;
    final runnable = services.canRunSourceModules;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        PreferenceCard(
          title: 'пакеты источников',
          subtitle:
              'пакетов: ${packages.length} · видеобиблиотек: ${services.availableSourceModules.length}',
          icon: AppIcons.plugs,
          trailing: directory == null
              ? null
              : IconButton(
                  tooltip: 'обновить список источников',
                  onPressed: busy ? null : onReload,
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const AppIcon(AppIcons.arrowClockwise, size: 18),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (directory != null) ...[
                SettingsFilePath(
                  label: 'папка источников',
                  path: directory,
                  isDirectory: true,
                ),
                Text(
                  'добавьте сюда папку пакета с manifest.json и скриптами .js. список обновится автоматически.',
                  style: preferenceHintStyle,
                ),
              ],
              Text(
                runnable
                    ? 'список показывает установленные модули. ответы серверов видны на экране выбора озвучки.'
                    : 'на этой платформе запуск js-модулей недоступен. можно посмотреть сведения о пакетах.',
                style: preferenceHintStyle,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: !runnable || busy ? null : onImport,
                  icon: const AppIcon(AppIcons.plugs, size: 16),
                  label: const Text('установить json-модуль'),
                ),
              ),
            ],
          ),
        ),
        if (warnings.isNotEmpty)
          SettingsDisclosure(
            key: const ValueKey('source-warnings'),
            title: 'ошибки загрузки',
            subtitle: 'предупреждений: ${warnings.length}',
            icon: AppIcons.warningCircle,
            warning: true,
            child: _Warnings(warnings),
          ),
        for (final package in packages)
          _PackageCard(
            key: ValueKey('source-package-${package.id}'),
            package: package,
            directory: directory,
            usage: usage,
            trust: services.sourceTrust,
            onRemove: !runnable || busy ? null : onRemove,
          ),
        PreferenceCard(
          title: 'порядок источников',
          subtitle: 'часто выбираемые библиотеки поднимаются выше. для начатого аниме сначала открывается источник последней озвучки.',
          icon: AppIcons.list,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Text(
                'сброс вернёт исходный порядок. история просмотра и выбранные озвучки сохранятся.',
                style: preferenceHintStyle,
              ),
              TextButton.icon(
                onPressed: busy || usage.isEmpty ? null : onResetUsage,
                icon: const AppIcon(AppIcons.arrowCounterClockwise, size: 16),
                label: const Text('сбросить статистику'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({
    super.key,
    required this.package,
    required this.directory,
    required this.usage,
    required this.trust,
    required this.onRemove,
  });

  final SourcePackage package;
  final String? directory;
  final Map<String, int> usage;
  final SourceModuleTrust Function(SourceModule) trust;
  final ValueChanged<String>? onRemove;

  @override
  Widget build(BuildContext context) {
    final kind = package.imported
        ? 'импорт из json'
        : package.id == SourcePackage.bundledId
        ? 'стандартный пакет'
        : 'пользовательский пакет';
    return SettingsDisclosure(
      title: '${package.name.toLowerCase()} · ${package.version}',
      subtitle: [
        kind,
        'видеобиблиотек: ${package.modules.length}',
        if (package.warnings.isNotEmpty) 'ошибок: ${package.warnings.length}',
      ].join(' · '),
      icon: AppIcons.broadcast,
      warning: package.warnings.isNotEmpty,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (directory case final root?)
            SettingsFilePath(
              label: 'папка пакета',
              path: p.join(root, package.id),
              isDirectory: true,
            ),
          if (package.warnings.isNotEmpty) _Warnings(package.warnings),
          for (final (index, module) in package.modules.indexed) ...[
            if (index > 0) Divider(height: 1, color: AppColors.border),
            _ModuleRow(
              module: module,
              filename: package.scriptNames[module.id],
              trust: trust(module),
              count: usage[module.id] ?? 0,
            ),
          ],
          if (package.imported)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onRemove == null
                    ? null
                    : () => onRemove!(package.id),
                icon: const AppIcon(AppIcons.trash, size: 16),
                label: const Text('удалить источник'),
              ),
            ),
        ],
      ),
    );
  }
}

class _ModuleRow extends StatelessWidget {
  const _ModuleRow({
    required this.module,
    required this.filename,
    required this.trust,
    required this.count,
  });

  final SourceModule module;
  final String? filename;
  final SourceModuleTrust trust;
  final int count;

  @override
  Widget build(BuildContext context) {
    final (status, color) = switch (trust) {
      SourceModuleTrust.bundled => ('встроенный модуль', AppColors.textSoft),
      SourceModuleTrust.allowed => ('запуск разрешён', AppColors.completed),
      SourceModuleTrust.denied => ('запуск запрещён', AppColors.danger),
      SourceModuleTrust.undecided => (
        'нужно разрешение на запуск',
        AppColors.gold,
      ),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        VoiceAvatar(title: module.displayName, source: module.id, size: 34),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 5,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    module.displayName.toLowerCase(),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(
                    status,
                    style: preferenceHintStyle.copyWith(color: color),
                  ),
                ],
              ),
              Text(
                'версия ${module.version} · ${filename ?? 'скрипт в json'} · выборов: ${formatNumber(count)}',
                style: preferenceHintStyle,
              ),
              Text(
                'разрешённые домены: ${module.hosts.join(', ')}',
                style: preferenceHintStyle,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Warnings extends StatelessWidget {
  const _Warnings(this.warnings);
  final List<String> warnings;

  @override
  Widget build(BuildContext context) => Text(
    warnings.join('\n'),
    style: preferenceHintStyle.copyWith(color: AppColors.danger),
  );
}
