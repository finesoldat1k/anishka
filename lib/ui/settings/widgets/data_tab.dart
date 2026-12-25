import 'package:anishka/config/image_proxy.dart';
import 'package:anishka/data/cache/cache_service.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:anishka/ui/settings/widgets/settings_disclosure.dart';
import 'package:anishka/ui/settings/widgets/settings_transfer_cards.dart';
import 'package:material_ui/material_ui.dart';

/// Data, cache, and import/export settings; the page owns all operations.
class DataTab extends StatelessWidget {
  const DataTab({
    super.key,
    required this.services,
    required this.settings,
    required this.stats,
    required this.loading,
    required this.clearing,
    required this.transferring,
    required this.transferringConfig,
    required this.onClearCache,
    required this.onExportBackup,
    required this.onImportBackup,
    required this.onExportConfig,
    required this.onImportConfig,
    required this.transferringSourceModule,
    required this.onImportSourceModule,
    required this.onRemoveSourceModule,
    required this.apiCacheCount,
  });

  final AppServices services;
  final AppSettingsStore settings;
  final CacheStats stats;
  final bool loading;
  final bool clearing;
  final bool transferring;
  final bool transferringConfig;
  final VoidCallback onClearCache;
  final VoidCallback onExportBackup;
  final VoidCallback onImportBackup;
  final VoidCallback onExportConfig;
  final VoidCallback onImportConfig;
  final bool transferringSourceModule;
  final VoidCallback onImportSourceModule;
  final void Function(String id) onRemoveSourceModule;
  final int apiCacheCount;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LayoutBuilder(
        builder: (context, constraints) {
          final cards = [
            TransferCard(
              title: 'резервная копия',
              subtitle: 'библиотека, прогресс, настройки и темы',
              hint: 'сохраните всё для переноса или восстановления. при загрузке можно объединить списки или заменить их.',
              icon: AppIcons.bookmark,
              busy: transferring || transferringConfig,
              primary: true,
              exportLabel: 'сохранить копию',
              importLabel: 'восстановить из файла',
              exportKey: 'backup-export',
              importKey: 'backup-import',
              onExport: onExportBackup,
              onImport: onImportBackup,
            ),
            TransferCard(
              title: 'только настройки',
              subtitle: 'оформление, плеер, языки и изображения',
              hint: 'перенесите привычные параметры. библиотека и прогресс сохранятся, а пользовательские темы можно добавить отдельным css-файлом.',
              icon: AppIcons.gear,
              busy: transferring || transferringConfig,
              exportLabel: 'сохранить настройки',
              importLabel: 'загрузить настройки',
              exportKey: 'config-export',
              importKey: 'config-import',
              onExport: onExportConfig,
              onImport: onImportConfig,
            ),
          ];
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          if (constraints.maxWidth >= 760 * scale) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 16),
                Expanded(child: cards[1]),
              ],
            );
          }
          return Column(
            children: [cards[0], const SizedBox(height: 12), cards[1]],
          );
        },
      ),
      const SizedBox(height: 24),
      PreferenceCard(
        title: 'прокси изображений',
        subtitle: 'помогает загружать недоступные напрямую постеры',
        icon: AppIcons.globe,
        trailing: Semantics(
          label: 'прокси изображений',
          child: Switch.adaptive(
            value: settings.proxyEnabled,
            onChanged: settings.setProxyEnabled,
            activeThumbColor: AppColors.planned,
            activeTrackColor: AppColors.planned.withValues(alpha: 0.3),
          ),
        ),
        child: settings.proxyEnabled
            ? PreferenceChoices<String?>(
                value: settings.preferredProxy,
                options: [
                  const PreferenceOption(
                    key: ValueKey('proxy-auto'),
                    value: null,
                    title: 'авто',
                    subtitle: 'подбирает прокси для каждого источника',
                    icon: AppIcons.sparkle,
                  ),
                  for (final proxy in ImageProxyConfig.proxies)
                    PreferenceOption(
                      key: ValueKey('proxy-${proxy.id}'),
                      value: proxy.id,
                      title: proxy.name.toLowerCase(),
                      subtitle: switch (proxy.id) {
                        'images.weserv.nl' =>
                          'оптимизация и загрузка изображений',
                        'r.jina.ai' => 'альтернативный доступ к источникам',
                        'cors.isteed.cc' => 'универсальный прокси изображений',
                        _ => 'загрузка изображений через allorigins',
                      },
                      icon: AppIcons.globe,
                    ),
                ],
                onChanged: settings.setPreferredProxy,
              )
            : Text(
                'прокси выключен. изображения загружаются напрямую; '
                'некоторые источники могут быть недоступны.',
                style: preferenceHintStyle,
              ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'кэш приложения',
        subtitle: 'изображения и ответы источников на этом устройстве',
        icon: AppIcons.images,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              loading ? '…' : stats.label.toLowerCase(),
              style: preferenceValueStyle,
            ),
            const SizedBox(height: 8),
            Text(
              '${stats.count} изображений · $apiCacheCount ответов api',
              style: preferenceHintStyle,
            ),
            const SizedBox(height: 4),
            Text(
              '${stats.temporaryLabel.toLowerCase()} во временном кэше',
              style: preferenceHintStyle,
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: clearing ? null : onClearCache,
                icon: clearing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const AppIcon(AppIcons.x, size: 16),
                label: Text(clearing ? 'очищаем' : 'очистить'),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'библиотека, прогресс просмотра и настройки сохранятся.',
              style: preferenceHintStyle,
            ),
          ],
        ),
      ),
      if (settings.config != null) ...[
        const SizedBox(height: 20),
        ConfigFilesCard(settings: settings),
      ],
      const SizedBox(height: 20),
      _SourceModulesCard(
        services: services,
        transferring: transferringSourceModule,
        onImport: onImportSourceModule,
        onRemove: onRemoveSourceModule,
      ),
    ],
  );
}

class _SourceModulesCard extends StatelessWidget {
  const _SourceModulesCard({
    required this.services,
    required this.transferring,
    required this.onImport,
    required this.onRemove,
  });

  final AppServices services;
  final bool transferring;
  final VoidCallback onImport;
  final void Function(String id) onRemove;

  @override
  Widget build(BuildContext context) {
    final modules = services.importedSourceModules;
    return PreferenceCard(
      title: 'пакеты источников',
      subtitle: 'видеобиблиотеки и javascript-модули',
      icon: AppIcons.plugs,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (services.sourceDirectory case final directory?) ...[
            SettingsFilePath(
              label: 'папка источников',
              path: directory,
              isDirectory: true,
            ),
            const SizedBox(height: 12),
            Text(
              'скопируйте сюда папку пакета с manifest.json и файлами .js. изменения подхватываются автоматически.',
              style: preferenceHintStyle,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: transferring ? null : services.reloadSourcePackages,
                icon: const AppIcon(AppIcons.arrowClockwise, size: 16),
                label: const Text('обновить список источников'),
              ),
            ),
          ],
          for (final package in services.sourcePackages.where(
            (item) => !item.imported,
          ))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('${package.name} · ${package.version}'.toLowerCase()),
              subtitle: Text(
                'источников: ${package.modules.length} · ${package.modules.map((module) => module.displayName).join(', ')}'
                    .toLowerCase(),
              ),
            ),
          if (services.sourceWarnings.isNotEmpty) ...[
            Text(
              services.sourceWarnings.join('\n').toLowerCase(),
              style: preferenceHintStyle.copyWith(color: AppColors.danger),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            services.canRunSourceModules
                ? 'модули выполняются в ограниченном runtime и запрашивают сеть только через разрешённые https-хосты.'
                : 'внешние модули отключены на этой платформе.',
            style: preferenceHintStyle,
          ),
          if (modules.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final module in modules)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(module.displayName.toLowerCase()),
                subtitle: Text(
                  'версия ${module.version.toLowerCase()} · ${module.hosts.join(', ')}',
                ),
                trailing: IconButton(
                  tooltip: 'удалить источник',
                  onPressed: transferring ? null : () => onRemove(module.id),
                  icon: const AppIcon(AppIcons.trash, size: 18),
                ),
              ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: !services.canRunSourceModules || transferring
                  ? null
                  : onImport,
              icon: transferring
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const AppIcon(AppIcons.plugs, size: 16),
              label: Text(
                transferring ? 'устанавливаем' : 'установить json-модуль',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
