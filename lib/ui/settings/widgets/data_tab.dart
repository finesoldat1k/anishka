import 'package:anishka/config/image_proxy.dart';
import 'package:anishka/data/cache/cache_service.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:anishka/ui/settings/widgets/settings_transfer_cards.dart';
import 'package:material_ui/material_ui.dart';

/// Data, cache, and import/export settings; the page owns all operations.
class DataTab extends StatelessWidget {
  const DataTab({
    super.key,
    required this.settings,
    required this.stats,
    required this.loading,
    required this.clearing,
    required this.transferring,
    required this.onClearCache,
    required this.onExportConfig,
    required this.onImportConfig,
    required this.apiCacheCount,
  });

  final AppSettingsStore settings;
  final CacheStats stats;
  final bool loading;
  final bool clearing;
  final bool transferring;
  final VoidCallback onClearCache;
  final VoidCallback onExportConfig;
  final VoidCallback onImportConfig;
  final int apiCacheCount;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TransferCard(
        title: 'только настройки',
        subtitle:
            'оформление, плеер, языки, изображения и частота выбора источников',
        hint: 'списки и прогресс при загрузке настроек сохранятся. чтобы перенести их вместе с темами, сделайте резервную копию в разделе «библиотека».',
        icon: AppIcons.gear,
        busy: transferring,
        exportLabel: 'сохранить настройки',
        importLabel: 'загрузить настройки',
        exportKey: 'config-export',
        importKey: 'config-import',
        onExport: onExportConfig,
        onImport: onImportConfig,
      ),
      const SizedBox(height: 12),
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
    ],
  );
}
