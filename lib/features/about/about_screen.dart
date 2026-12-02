import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/service_info.dart';
import '../../core/cache/cache_service.dart';
import '../../core/config/image_proxy.dart';
import '../../core/services/app_services.dart';
import '../../core/storage/app_backup_service.dart';
import '../../core/storage/app_settings_store.dart';
import '../../core/storage/library_store.dart';
import '../../core/storage/playback_settings_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_scroll_behavior.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_palette.dart';
import '../../core/utils/errors.dart';
import '../../ui/icons/app_icons.dart';
import '../../ui/widgets/app_back_button.dart';
import '../../ui/widgets/app_ink_well.dart';
import '../../ui/widgets/brand_mark.dart';
import '../../ui/widgets/playback_preferences.dart';
import '../../ui/widgets/playback_settings_footer.dart';
import '../../ui/widgets/preference_card.dart';
import '../../ui/widgets/preference_choices.dart';
import '../../ui/widgets/video_preferences.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  CacheStats _stats = CacheStats.empty;
  bool _loadingStats = true;
  bool _clearing = false;
  ServicesHealth? _health;
  bool _checkingHealth = false;
  bool _transferringData = false;
  bool _transferringConfig = false;
  bool _transferringTheme = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _refreshStats();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _refreshStats() async {
    CacheStats stats;
    try {
      stats = await context.read<AppServices>().cacheStats();
    } catch (_) {
      stats = CacheStats.empty;
    }
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _loadingStats = false;
    });
  }

  Future<void> _checkHealth() async {
    if (_checkingHealth) return;
    setState(() => _checkingHealth = true);
    try {
      final health = await context.read<AppServices>().healthCheck();
      if (mounted) setState(() => _health = health);
    } catch (error) {
      if (mounted) _showSnack(userMessage(error));
    } finally {
      if (mounted) setState(() => _checkingHealth = false);
    }
  }

  Future<void> _clearCache() async {
    if (_clearing) return;
    setState(() => _clearing = true);
    try {
      await context.read<AppServices>().clearCache();
      await _refreshStats();
      if (mounted) _showSnack('кэш очищен');
    } catch (error) {
      if (mounted) _showSnack(userMessage(error));
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  AppBackupService _backupService() => AppBackupService(
    library: context.read<LibraryStore>(),
    appearance: context.read<AppSettingsStore>(),
    playback: context.read<PlaybackSettingsStore>(),
    services: context.read<AppServices>(),
  );

  String _fileError(Object error) => switch (error) {
    FormatException(:final message) => message,
    UnsupportedError() => 'выбор файлов недоступен на этой платформе',
    _ => userMessage(error),
  };

  Future<void> _exportBackup() async {
    if (_transferringData) return;
    setState(() => _transferringData = true);
    try {
      final bytes = Uint8List.fromList(
        utf8.encode(_backupService().exportJson()),
      );
      if (bytes.length > maxBackupBytes) {
        throw const FormatException(
          'Библиотека слишком велика для одного файла резервной копии.',
        );
      }
      final output = await FilePicker.saveFile(
        dialogTitle: 'сохранить резервную копию',
        fileName: 'anishka-backup.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (!mounted || output == null) return;
      _showSnack('резервная копия сохранена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringData = false);
    }
  }

  Future<void> _importBackup() async {
    if (_transferringData) return;
    setState(() => _transferringData = true);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'выбрать резервную копию',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return;
      final length = await file.length();
      if (length != null && length > maxBackupBytes) {
        throw const FormatException('Файл резервной копии превышает 8 МБ.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > maxBackupBytes) {
        throw const FormatException('Файл резервной копии превышает 8 МБ.');
      }
      final preview = BackupPreview.parse(utf8.decode(bytes));
      if (!mounted) return;
      final mode = await showDialog<_BackupImportMode>(
        context: context,
        builder: (context) => _BackupPreviewDialog(preview: preview),
      );
      if (!mounted || mode == null) return;
      if (mode == _BackupImportMode.replace) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('заменить библиотеку?'),
            content: const Text(
              'Текущие списки и прогресс просмотра будут заменены данными файла. '
              'Настройки приложения также будут восстановлены из копии.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('заменить библиотеку'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      await _backupService().importJson(
        preview,
        replaceLibrary: mode == _BackupImportMode.replace,
      );
      if (mounted) _showSnack('резервная копия восстановлена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringData = false);
    }
  }

  Future<void> _exportConfig() async {
    if (_transferringConfig) return;
    setState(() => _transferringConfig = true);
    try {
      final bytes = Uint8List.fromList(
        utf8.encode(_backupService().exportConfigJson()),
      );
      final output = await FilePicker.saveFile(
        dialogTitle: 'сохранить конфигурацию',
        fileName: 'anishka-config.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (!mounted || output == null) return;
      _showSnack('конфигурация сохранена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringConfig = false);
    }
  }

  Future<void> _importConfig() async {
    if (_transferringConfig) return;
    setState(() => _transferringConfig = true);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'выбрать конфигурацию Анишки',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return;
      final length = await file.length();
      if (length != null && length > maxBackupBytes) {
        throw const FormatException('Файл конфигурации превышает 8 МБ.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > maxBackupBytes) {
        throw const FormatException('Файл конфигурации превышает 8 МБ.');
      }
      final preview = AppConfigPreview.parse(utf8.decode(bytes));
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => _ConfigPreviewDialog(preview: preview),
      );
      if (!mounted || confirmed != true) return;
      await _backupService().importConfig(preview);
      if (mounted) _showSnack('конфигурация применена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringConfig = false);
    }
  }

  Future<void> _importTheme() async {
    if (_transferringTheme) return;
    setState(() => _transferringTheme = true);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'выбрать CSS-тему',
        type: FileType.custom,
        allowedExtensions: const ['css'],
      );
      if (file == null) return;
      final length = await file.length();
      if (length != null && length > 64 * 1024) {
        throw const FormatException('Файл темы превышает 64 КБ.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 64 * 1024) {
        throw const FormatException('Файл темы превышает 64 КБ.');
      }
      final css = utf8.decode(bytes);
      final palette = ThemePalette.parseCss(css);
      if (!mounted) return;
      final suggestedName = file.name.replaceFirst(
        RegExp(r'\.css$', caseSensitive: false),
        '',
      );
      final name = await showDialog<String>(
        context: context,
        builder: (context) => _ThemeImportPreviewDialog(
          initialName: suggestedName,
          palette: palette,
        ),
      );
      if (!mounted || name == null) return;
      context.read<AppSettingsStore>().importCssTheme(name: name, css: css);
      _showSnack('тема «$name» применена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringTheme = false);
    }
  }

  Future<void> _exportTheme() async {
    if (_transferringTheme) return;
    setState(() => _transferringTheme = true);
    try {
      final theme = context.read<AppSettingsStore>().selectedTheme;
      final css = theme.palette.toCss(name: theme.name);
      final output = await FilePicker.saveFile(
        dialogTitle: 'экспортировать CSS-тему',
        fileName: '${theme.id}.css',
        bytes: Uint8List.fromList(utf8.encode(css)),
        mimeType: 'text/css',
      );
      if (!mounted || output == null) return;
      _showSnack('CSS-тема сохранена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringTheme = false);
    }
  }

  Future<void> _removeSelectedTheme() async {
    final settings = context.read<AppSettingsStore>();
    final theme = settings.selectedTheme;
    if (theme.builtIn) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('удалить тему?'),
        content: Text('Тема «${theme.name}» будет удалена с этого устройства.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('удалить'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (settings.removeCustomTheme(theme.id)) {
      _showSnack('тема удалена');
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettingsStore>();
    final services = context.watch<AppServices>();
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final compact = MediaQuery.sizeOf(context).width < 760 * textScale;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: AppBackScope(
        onBack: _back,
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: AppWheelScroll(
                child: SingleChildScrollView(
                  key: const PageStorageKey('settings'),
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    compact ? 16 : 32,
                    16,
                    compact ? 16 : 32,
                    40,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(left: 60),
                        child: Text(
                          'настройки',
                          style: TextStyle(
                            fontFamily: AppFonts.display,
                            fontWeight: FontWeight.w600,
                            fontSize: 18,
                            letterSpacing: -0.4,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                      const SizedBox(height: 26),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: TabBar(
                          controller: _tabController,
                          isScrollable: compact,
                          tabAlignment: compact ? TabAlignment.start : null,
                          indicatorSize: TabBarIndicatorSize.tab,
                          indicatorPadding: const EdgeInsets.all(4),
                          indicator: BoxDecoration(
                            color: AppColors.planned.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.planned.withValues(alpha: 0.3),
                            ),
                          ),
                          dividerColor: Colors.transparent,
                          labelColor: AppColors.text,
                          unselectedLabelColor: AppColors.textMuted,
                          labelStyle: const TextStyle(
                            fontFamily: AppFonts.body,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                          tabs: [
                            for (final tab in const [
                              (AppIcons.eye, 'внешний вид'),
                              (AppIcons.video, 'плеер'),
                              (AppIcons.plugs, 'источники'),
                              (AppIcons.images, 'данные'),
                              (AppIcons.info, 'о приложении'),
                            ])
                              Tab(
                                height: 32 + 24 * textScale,
                                icon: AppIcon(tab.$1, size: 16),
                                text: tab.$2,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      AnimatedBuilder(
                        animation: _tabController,
                        builder: (context, _) => [
                          _AppearanceTab(
                            settings: settings,
                            transferringTheme: _transferringTheme,
                            onImportTheme: _importTheme,
                            onExportTheme: _exportTheme,
                            onRemoveTheme: _removeSelectedTheme,
                          ),
                          _VideoTab(
                            settings: context.watch<PlaybackSettingsStore>(),
                          ),
                          _ServicesTab(
                            services: services,
                            health: _health,
                            checking: _checkingHealth,
                            onCheckHealth: _checkHealth,
                          ),
                          _DataTab(
                            settings: settings,
                            stats: _stats,
                            loading: _loadingStats,
                            clearing: _clearing,
                            transferring: _transferringData,
                            transferringConfig: _transferringConfig,
                            onClearCache: _clearCache,
                            onExportBackup: _exportBackup,
                            onImportBackup: _importBackup,
                            onExportConfig: _exportConfig,
                            onImportConfig: _importConfig,
                            apiCacheCount: services.persistentCacheCount,
                          ),
                          const _AboutTab(),
                        ][_tabController.index],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'анишка · версия 1.0.0',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppFonts.body,
                          fontSize: 10.5,
                          color: AppColors.textFaint,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AppearanceTab extends StatelessWidget {
  const _AppearanceTab({
    required this.settings,
    required this.transferringTheme,
    required this.onImportTheme,
    required this.onExportTheme,
    required this.onRemoveTheme,
  });

  final AppSettingsStore settings;
  final bool transferringTheme;
  final VoidCallback onImportTheme;
  final VoidCallback onExportTheme;
  final VoidCallback onRemoveTheme;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PreferenceCard(
        title: 'цветовая тема',
        subtitle: 'встроенные темы и оформление из CSS-файла',
        icon: AppIcons.images,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final theme in settings.themes)
                  _ThemeChoice(
                    theme: theme,
                    selected: theme.id == settings.themeId,
                    onTap: () => settings.selectTheme(theme.id),
                  ),
              ],
            ),
            if (!settings.selectedTheme.builtIn) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onRemoveTheme,
                  icon: const AppIcon(AppIcons.x, size: 16),
                  label: const Text('удалить выбранную тему'),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: transferringTheme ? null : onImportTheme,
                  icon: transferringTheme
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const AppIcon(AppIcons.arrowClockwise, size: 16),
                  label: const Text('импортировать CSS'),
                ),
                TextButton.icon(
                  onPressed: transferringTheme ? null : onExportTheme,
                  icon: const AppIcon(AppIcons.arrowSquareOut, size: 16),
                  label: const Text('экспортировать выбранную'),
                ),
                TextButton.icon(
                  onPressed: settings.themeId == AppThemeDefinition.graphite.id
                      ? null
                      : () => settings.selectTheme(
                          AppThemeDefinition.graphite.id,
                        ),
                  icon: const AppIcon(AppIcons.arrowCounterClockwise, size: 16),
                  label: const Text('сбросить тему'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'пользовательских тем: ${settings.themes.where((theme) => !theme.builtIn).length} из 12',
              style: preferenceHintStyle,
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'вид каталога',
        subtitle: 'единый вид для каталога, библиотеки и поиска',
        icon: AppIcons.squaresFour,
        child: PreferenceChoices<AnimeViewMode>(
          value: settings.viewMode,
          options: const [
            PreferenceOption(
              value: AnimeViewMode.grid,
              title: 'сетка',
              subtitle: 'крупные постеры и акцент на обложках',
              icon: AppIcons.squaresFour,
            ),
            PreferenceOption(
              value: AnimeViewMode.list,
              title: 'список',
              subtitle: 'больше информации о каждом тайтле',
              icon: AppIcons.list,
            ),
          ],
          onChanged: settings.setViewMode,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'размер текста',
        subtitle: 'дополняет системный размер шрифта',
        icon: AppIcons.textT,
        child: _AppearanceScaleChoices<AppTextSize>(
          value: settings.textSize,
          options: AppTextSize.values,
          label: (size) => size.label,
          onChanged: settings.setTextSize,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'размер значков',
        subtitle: 'масштабирует значки во всём приложении',
        icon: AppIcons.images,
        child: _AppearanceScaleChoices<AppIconSize>(
          value: settings.iconSize,
          options: AppIconSize.values,
          label: (size) => size.label,
          onChanged: settings.setIconSize,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'размер карточек аниме',
        subtitle: 'изменяет размер постеров и число карточек в строке',
        icon: AppIcons.filmStrip,
        child: _AppearanceScaleChoices<AnimeCardSize>(
          value: settings.animeCardSize,
          options: AnimeCardSize.values,
          label: (size) => size.label,
          onChanged: settings.setAnimeCardSize,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'плотность интерфейса',
        subtitle: 'настройка расстояний между элементами и карточками',
        icon: AppIcons.squaresFour,
        child: _AppearanceScaleChoices<InterfaceDensity>(
          value: settings.density,
          options: InterfaceDensity.values,
          label: (density) => density.label,
          onChanged: settings.setDensity,
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            'настройки сохраняются автоматически',
            style: preferenceHintStyle,
          ),
          TextButton.icon(
            onPressed: settings.isAppearanceDefault
                ? null
                : settings.resetAppearance,
            icon: const AppIcon(AppIcons.arrowCounterClockwise, size: 16),
            label: const Text('сбросить вид'),
          ),
        ],
      ),
    ],
  );
}

class _AppearanceScaleChoices<T> extends StatelessWidget {
  const _AppearanceScaleChoices({
    required this.value,
    required this.options,
    required this.label,
    required this.onChanged,
  });

  final T value;
  final List<T> options;
  final String Function(T value) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final option in options)
        PreferenceChip(
          label: label(option),
          selected: value == option,
          onPressed: () => onChanged(option),
        ),
    ],
  );
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  final AppThemeDefinition theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: 'тема ${theme.name}${selected ? ', выбрана' : ''}',
    child: Material(
      color: selected
          ? AppColors.planned.withValues(alpha: 0.1)
          : AppColors.backgroundLift,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? AppColors.planned : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 132, maxWidth: 185),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  theme.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? AppColors.text : AppColors.textSoft,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  theme.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    for (final token in const [
                      'background',
                      'surface-high',
                      'planned',
                      'text',
                      'watching',
                    ]) ...[
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: Color(theme.palette[token]),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.borderStrong),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _VideoTab extends StatelessWidget {
  const _VideoTab({required this.settings});
  final PlaybackSettingsStore settings;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PlaybackPreferences(settings: settings),
      const SizedBox(height: 12),
      VideoPreferences(settings: settings),
      const SizedBox(height: 16),
      PlaybackSettingsFooter(onReset: settings.reset),
    ],
  );
}

class _ServicesTab extends StatelessWidget {
  const _ServicesTab({
    required this.services,
    required this.health,
    required this.checking,
    required this.onCheckHealth,
  });

  final AppServices services;
  final ServicesHealth? health;
  final bool checking;
  final VoidCallback onCheckHealth;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _ServiceGroup(
        title: 'метаданные',
        subtitle: 'каталог, поиск, описания и постеры',
        icon: AppIcons.plugs,
        providers: services.allMetadata,
        enabled: services.isMetadataEnabled,
        toggle: services.toggleMetadata,
        health: health?.metadata ?? const [],
        roles: const {
          'shikimori': 'основной каталог, поиск, постеры и кадры',
          'anilist': 'описания, студии, жанры, рейтинг и трейлеры',
          'jikan': 'запасные названия, описания и постеры',
          'kitsu': 'английские названия, обложки и трейлеры',
          'yani': 'постеры, студии, озвучки и связи',
        },
      ),
      const SizedBox(height: 12),
      _ServiceGroup(
        title: 'источники видео',
        subtitle: 'озвучки, субтитры и серии',
        icon: AppIcons.filmStrip,
        providers: services.allSources,
        enabled: services.isSourceEnabled,
        toggle: services.toggleSource,
        health: health?.sources ?? const [],
        roles: const {
          'anilibria': 'озвучка студии и hls-серии',
          'yani': 'агрегатор студий, серии и треки',
          'kodik': 'озвучки kodik и прямые hls-потоки',
          'hdrezka': 'озвучки hdrezka, сериалы и фильмы',
          'animevost': 'озвучка animevost и mp4-серии',
          'sameband': 'озвучка sameband и hls-серии',
          'anilibme': 'озвучка animelib, mp4 и kodik',
          'sibnet': 'поиск серий на sibnet и озвучки из yani',
        },
      ),
      const SizedBox(height: 12),
      _HealthCard(
        checking: checking,
        results: [...?health?.metadata, ...?health?.sources],
        onCheck: onCheckHealth,
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'приоритет метаданных',
        subtitle: 'перетащите источник выше, чтобы пробовать его первым',
        icon: AppIcons.list,
        child: _PriorityList(
          providers: services.registry.enabledMetadata,
          onReorder: services.reorderMetadata,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'приоритет источников видео',
        subtitle: 'порядок выбора озвучки при воспроизведении',
        icon: AppIcons.filmStrip,
        child: _PriorityList(
          providers: services.registry.enabledSources,
          onReorder: services.reorderSources,
        ),
      ),
    ],
  );
}

class _ServiceGroup extends StatelessWidget {
  const _ServiceGroup({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.providers,
    required this.enabled,
    required this.toggle,
    required this.health,
    required this.roles,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<ServiceInfo> providers;
  final bool Function(String) enabled;
  final void Function(String, bool) toggle;
  final List<ServiceHealth> health;
  final Map<String, String> roles;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    title: title,
    subtitle: subtitle,
    icon: icon,
    child: Column(
      children: [
        for (var index = 0; index < providers.length; index++) ...[
          if (index > 0) const SizedBox(height: 8),
          _ServiceTile(
            provider: providers[index],
            role: roles[providers[index].id] ?? 'источник данных',
            value: enabled(providers[index].id),
            onChanged: (value) => toggle(providers[index].id, value),
            health: health
                .where((result) => result.id == providers[index].id)
                .firstOrNull,
          ),
        ],
      ],
    ),
  );
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.provider,
    required this.role,
    required this.value,
    required this.onChanged,
    required this.health,
  });

  final ServiceInfo provider;
  final String role;
  final bool value;
  final ValueChanged<bool> onChanged;
  final ServiceHealth? health;

  @override
  Widget build(BuildContext context) => Material(
    color: value
        ? AppColors.planned.withValues(alpha: 0.06)
        : AppColors.backgroundLift,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(
        color: value
            ? AppColors.planned.withValues(alpha: 0.25)
            : AppColors.border,
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: AppInkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    provider.displayName.toLowerCase(),
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: value ? AppColors.text : AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    health?.error ?? role,
                    style: preferenceHintStyle.copyWith(
                      color: health?.ok == false
                          ? AppColors.danger
                          : AppColors.textMuted,
                    ),
                  ),
                  if (health != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      health!.ok
                          ? 'доступен${health!.latency == null ? '' : ' · ${health!.latency!.inMilliseconds} мс'}'
                          : 'сейчас недоступен',
                      style: preferenceHintStyle.copyWith(
                        color: health!.ok
                            ? AppColors.planned
                            : AppColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch.adaptive(
              value: value,
              onChanged: onChanged,
              activeThumbColor: AppColors.planned,
              activeTrackColor: AppColors.planned.withValues(alpha: 0.3),
            ),
          ],
        ),
      ),
    ),
  );
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({
    required this.checking,
    required this.results,
    required this.onCheck,
  });

  final bool checking;
  final List<ServiceHealth> results;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    title: 'доступность источников',
    subtitle: 'недоступные сервисы пропускаются автоматически',
    icon: AppIcons.compass,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          checking
              ? 'проверяем источники…'
              : results.isEmpty
              ? 'проверка ещё не запускалась'
              : 'работают ${results.where((result) => result.ok).length} '
                    'из ${results.length} сервисов',
          style: preferenceHintStyle,
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: checking ? null : onCheck,
            icon: checking
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const AppIcon(AppIcons.arrowClockwise, size: 16),
            label: Text(checking ? 'проверяем' : 'проверить источники'),
          ),
        ),
      ],
    ),
  );
}

class _PriorityList extends StatefulWidget {
  const _PriorityList({required this.providers, required this.onReorder});
  final List<ServiceInfo> providers;
  final void Function(int, int) onReorder;

  @override
  State<_PriorityList> createState() => _PriorityListState();
}

class _PriorityListState extends State<_PriorityList> {
  late List<ServiceInfo> _providers = List.of(widget.providers);

  @override
  void didUpdateWidget(_PriorityList oldWidget) {
    super.didUpdateWidget(oldWidget);
    _providers = List.of(widget.providers);
  }

  @override
  Widget build(BuildContext context) {
    if (_providers.isEmpty) {
      return Text(
        'включите хотя бы один источник выше',
        style: preferenceHintStyle,
      );
    }
    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorderItem: (oldIndex, newIndex) {
        setState(() {
          _providers.insert(newIndex, _providers.removeAt(oldIndex));
        });
        widget.onReorder(oldIndex, newIndex);
      },
      children: [
        for (var index = 0; index < _providers.length; index++)
          Container(
            key: ValueKey(_providers[index].id),
            margin: EdgeInsets.only(top: index == 0 ? 0 : 8),
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: BoxDecoration(
              color: AppColors.backgroundLift,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.planned.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${index + 1}'.padLeft(2, '0'),
                    style: TextStyle(
                      fontFamily: AppFonts.display,
                      fontSize: 11,
                      color: AppColors.planned,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _providers[index].displayName.toLowerCase(),
                    style: TextStyle(fontSize: 13, color: AppColors.text),
                  ),
                ),
                ReorderableDragStartListener(
                  index: index,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: AppIcon(
                      AppIcons.dotsThreeVertical,
                      size: 20,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DataTab extends StatelessWidget {
  const _DataTab({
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
    required this.apiCacheCount,
  });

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
  final int apiCacheCount;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PreferenceCard(
        title: 'прокси изображений',
        subtitle: 'помогает загружать недоступные напрямую постеры',
        icon: AppIcons.globe,
        trailing: Switch.adaptive(
          value: settings.proxyEnabled,
          onChanged: settings.setProxyEnabled,
          activeThumbColor: AppColors.planned,
          activeTrackColor: AppColors.planned.withValues(alpha: 0.3),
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
                      title: proxy.name,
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
        title: 'конфигурация приложения',
        subtitle: 'перенос настроек без библиотеки и прогресса',
        icon: AppIcons.gear,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Профиль включает оформление и пользовательские темы, параметры '
              'плеера, источники и настройки изображений. При применении '
              'библиотека и прогресс просмотра останутся на месте.',
              style: preferenceHintStyle,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: transferringConfig ? null : onExportConfig,
                  icon: transferringConfig
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const AppIcon(AppIcons.arrowSquareOut, size: 16),
                  label: const Text('экспортировать конфиг'),
                ),
                OutlinedButton.icon(
                  onPressed: transferringConfig ? null : onImportConfig,
                  icon: const AppIcon(AppIcons.arrowClockwise, size: 16),
                  label: const Text('импортировать конфиг'),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'перенос данных',
        subtitle: 'библиотека, прогресс просмотра и настройки в одном файле',
        icon: AppIcons.arrowSquareOut,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'JSON-копия включает списки «смотрю», «просмотрено», '
              '«в планах», «избранное», текущую серию и позицию просмотра.',
              style: preferenceHintStyle,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: transferring ? null : onExportBackup,
                  icon: transferring
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const AppIcon(AppIcons.arrowSquareOut, size: 16),
                  label: const Text('экспортировать JSON'),
                ),
                OutlinedButton.icon(
                  onPressed: transferring ? null : onImportBackup,
                  icon: const AppIcon(AppIcons.arrowClockwise, size: 16),
                  label: const Text('импортировать JSON'),
                ),
              ],
            ),
          ],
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
            Text(loading ? '…' : stats.label, style: preferenceValueStyle),
            const SizedBox(height: 8),
            Text(
              '${stats.count} изображений · $apiCacheCount ответов api',
              style: preferenceHintStyle,
            ),
            const SizedBox(height: 4),
            Text(
              '${stats.temporaryLabel} во временном кэше',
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
    ],
  );
}

enum _BackupImportMode { merge, replace }

class _ConfigPreviewDialog extends StatelessWidget {
  const _ConfigPreviewDialog({required this.preview});

  final AppConfigPreview preview;

  @override
  Widget build(BuildContext context) {
    final appearance = preview.settings['appearance'] as Map<String, dynamic>;
    final playback = preview.settings['playback'] as Map<String, dynamic>;
    final sources = preview.settings['sources'] as Map<String, dynamic>;
    final enabledSources = (sources['videoEnabled'] as List).length;
    final enabledMetadata = (sources['metadataEnabled'] as List).length;

    return AlertDialog(
      title: const Text('проверка конфигурации'),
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
                (
                  'оформление',
                  '${appearance['themeId']} · ${appearance['view']}',
                ),
                ('пользовательские темы', '${preview.customThemeCount}'),
                ('плеер', '${playback['quality']} · ${playback['volume']}%'),
                (
                  'источники',
                  '$enabledMetadata метаданных · $enabledSources видео',
                ),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(item.$1)),
                      Text(item.$2, style: preferenceHintStyle),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                'Настройки изображений также будут обновлены. Библиотека, '
                'списки и прогресс просмотра останутся без изменений.',
                style: preferenceHintStyle,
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
          onPressed: () => Navigator.pop(context, true),
          child: const Text('применить конфиг'),
        ),
      ],
    );
  }
}

class _BackupPreviewDialog extends StatelessWidget {
  const _BackupPreviewDialog({required this.preview});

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
              'Настройки внешнего вида, плеера, источников и изображений '
              'будут восстановлены из файла. Выберите, как поступить '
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
        onPressed: () => Navigator.pop(context, _BackupImportMode.merge),
        child: const Text('объединить'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _BackupImportMode.replace),
        child: const Text('заменить'),
      ),
    ],
  );
}

class _ThemeImportPreviewDialog extends StatefulWidget {
  const _ThemeImportPreviewDialog({
    required this.initialName,
    required this.palette,
  });

  final String initialName;
  final ThemePalette palette;

  @override
  State<_ThemeImportPreviewDialog> createState() =>
      _ThemeImportPreviewDialogState();
}

class _ThemeImportPreviewDialogState extends State<_ThemeImportPreviewDialog> {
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
                          '--$token · ${Color(palette[token]).toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}',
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

final TextStyle _bodyStyle = TextStyle(
  fontFamily: AppFonts.body,
  fontSize: 13,
  height: 1.6,
  color: AppColors.textSoft,
);

class _AboutTab extends StatelessWidget {
  const _AboutTab();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.planned.withValues(alpha: 0.16),
              AppColors.surface,
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.planned.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            BrandMark(size: 48, showName: false),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'анишка',
                    style: TextStyle(
                      fontFamily: AppFonts.display,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text('аниме без лишнего', style: preferenceHintStyle),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'что это',
        icon: AppIcons.sparkle,
        child: Text(
          'анишка — спокойный клиент для аниме. каталог и поиск работают '
          'через shikimori, серии воспроизводятся с открытых источников, '
          'а библиотека хранится на вашем устройстве.',
          style: _bodyStyle,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'источники данных',
        subtitle: 'каталог, метаданные и видео',
        icon: AppIcons.broadcast,
        child: Column(
          children: [
            _SourceRow(
              name: 'shikimori',
              role: 'каталог, поиск, постеры и кадры',
              url: 'https://shikimori.io',
            ),
            _SourceRow(
              name: 'anilist',
              role: 'дополнительные метаданные и постеры',
              url: 'https://anilist.co',
            ),
            _SourceRow(
              name: 'anilibria',
              role: 'озвучка студии и hls-серии',
              url: 'https://anilibria.top',
            ),
            _SourceRow(
              name: 'yani',
              role: 'агрегатор студий, серии и треки',
              url: 'https://yani.tv',
            ),
            _SourceRow(
              name: 'kodik',
              role: 'озвучки и прямые hls-потоки',
              url: 'https://kodik.info',
            ),
            _SourceRow(
              name: 'hdrezka',
              role: 'озвучки, сериалы и фильмы',
              url: 'https://hdrezka-home.tv',
            ),
            _SourceRow(
              name: 'animevost',
              role: 'озвучка студии и mp4-серии',
              url: 'https://animevost.org',
            ),
            _SourceRow(
              name: 'sameband',
              role: 'озвучка sameband studio',
              url: 'https://sameband.studio',
            ),
            _SourceRow(
              name: 'sibnet',
              role: 'видеохостинг · собственный поиск и индекс yani',
              url: 'https://video.sibnet.ru',
            ),
            _SourceRow(
              name: 'anilibme',
              role: 'озвучка animelib',
              url: 'https://animelib.org',
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'библиотека и приватность',
        icon: AppIcons.lock,
        child: Text(
          'избранное, закладки и прогресс просмотра хранятся локально. '
          'аккаунт не нужен, аналитика не собирается.',
          style: _bodyStyle,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'дисклеймер',
        icon: AppIcons.gavel,
        child: Text(
          'приложение не хранит и не распространяет видео. серии, постеры '
          'и описания принадлежат их авторам и правообладателям. '
          'источники можно включить или выключить в настройках.',
          style: _bodyStyle,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'разработка',
        icon: AppIcons.buildings,
        child: Column(
          children: [
            _SourceRow(
              name: 'flutter',
              role: 'интерфейс на всех платформах',
              url: 'https://flutter.dev',
            ),
            _SourceRow(
              name: 'media_kit',
              role: 'видеоплеер с поддержкой hls',
              url: 'https://github.com/media-kit/media-kit',
            ),
            _SourceRow(
              name: 'go_router',
              role: 'навигация между экранами',
              url: 'https://pub.dev/packages/go_router',
            ),
          ],
        ),
      ),
    ],
  );
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({required this.name, required this.role, required this.url});
  final String name;
  final String role;
  final String url;

  Future<void> _open() async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // External links are optional.
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: AppColors.backgroundLift,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: AppInkWell(
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(role, style: preferenceHintStyle),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AppIcon(
                AppIcons.arrowSquareOut,
                size: 16,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
