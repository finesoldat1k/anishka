import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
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
import '../../core/storage/theme_repository.dart';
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
import '../../ui/widgets/preference_card.dart';
import '../../ui/widgets/preference_choices.dart';
import '../../ui/widgets/video_preferences.dart';
import '../../ui/widgets/language_preferences.dart';
import 'theme_editor.dart';
import 'settings_layout.dart';
import 'themes_settings.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final TabController _tabController;
  final ScrollController _scroll = AppWheelScrollController();
  int _selectedIndex = 0;
  static const _sections = [
    (
      AppIcons.eye,
      'внешний вид',
      'Каталог, размеры текста и плотность интерфейса.',
    ),
    (
      AppIcons.sparkle,
      'темы',
      'Выберите палитру или создайте свою в редакторе.',
    ),
    (AppIcons.video, 'видео', 'Качество, декодирование и запас видео.'),
    (
      AppIcons.speakerHigh,
      'аудио',
      'Громкость и предпочтительный язык озвучки.',
    ),
    (
      AppIcons.subtitles,
      'субтитры',
      'Предпочтительный язык и отключение субтитров.',
    ),
    (
      AppIcons.play,
      'воспроизведение',
      'Пропуск заставки и переход к следующим сериям.',
    ),
    (AppIcons.plugs, 'источники', 'Сервисы, их доступность и порядок выбора.'),
    (AppIcons.images, 'данные', 'Файлы настроек, резервные копии и кэш.'),
    (AppIcons.info, 'о приложении', 'Об Анишке, источниках и разработке.'),
  ];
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
    _tabController = TabController(length: _sections.length, vsync: this);
    _tabController.addListener(_changeSection);
    WidgetsBinding.instance.addObserver(this);
    _refreshStats();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _scroll.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _changeSection() {
    if (_selectedIndex == _tabController.index) return;
    FocusScope.of(context).unfocus();
    setState(() => _selectedIndex = _tabController.index);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<AppSettingsStore>().themeRepository?.reload();
    }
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
        utf8.encode(await _backupService().exportConfigJson()),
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
    final backup = _backupService();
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
      final preview = await backup.previewConfig(utf8.decode(bytes));
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => _ConfigPreviewDialog(preview: preview),
      );
      if (!mounted || confirmed != true) return;
      await backup.importConfig(preview);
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
      final importedTheme = ThemeRepository.fromFile(file.name, css);
      if (!mounted) return;
      final name = await showDialog<String>(
        context: context,
        builder: (context) => _ThemeImportPreviewDialog(
          initialName: importedTheme.name,
          palette: importedTheme.palette,
        ),
      );
      if (!mounted || name == null) return;
      await context.read<AppSettingsStore>().importCssTheme(
        name: name,
        css: css,
      );
      if (mounted) _showSnack('тема «$name» применена');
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
      final css = theme.builtIn
          ? theme.palette.toCss(name: theme.name)
          : ThemeRepository.fileContents(theme);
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
    try {
      if (await settings.removeCustomTheme(theme.id) && mounted) {
        _showSnack('тема удалена');
      }
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    }
  }

  Future<void> _editTheme({bool edit = false, bool create = false}) async {
    final settings = context.read<AppSettingsStore>();
    try {
      final result = await showDialog<AppThemeDefinition>(
        context: context,
        barrierDismissible: false,
        builder: (context) => ThemeEditor(
          settings: settings,
          base: create ? AppThemeDefinition.graphite : settings.selectedTheme,
          edit: edit,
        ),
      );
      if (mounted && result != null) {
        _showSnack('тема «${result.name}» сохранена');
      }
    } finally {
      settings.previewTheme(null);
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
    final playback = context.watch<PlaybackSettingsStore>();
    final content = switch (_selectedIndex) {
      0 => _AppearanceTab(settings: settings),
      1 => _AppearanceTab(
        settings: settings,
        showThemes: true,
        transferringTheme: _transferringTheme,
        onImportTheme: _importTheme,
        onExportTheme: _exportTheme,
        onRemoveTheme: _removeSelectedTheme,
        onCreateTheme: () => _editTheme(create: true),
        onCloneTheme: () => _editTheme(),
        onEditTheme: () => _editTheme(edit: true),
      ),
      2 => _VideoTab(settings: playback),
      3 => Column(
        children: [
          PlaybackPreferences(
            settings: playback,
            showPlayback: false,
            showLanguages: false,
          ),
          const SizedBox(height: 12),
          LanguagePreferences(settings: playback, showSubtitles: false),
        ],
      ),
      4 => Column(
        children: [LanguagePreferences(settings: playback, showAudio: false)],
      ),
      5 => Column(
        children: [
          PlaybackPreferences(
            settings: playback,
            showVolume: false,
            showLanguages: false,
          ),
        ],
      ),
      6 => _ServicesTab(
        services: services,
        health: _health,
        checking: _checkingHealth,
        onCheckHealth: _checkHealth,
      ),
      7 => _DataTab(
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
      _ => const _AboutTab(),
    };

    final reset = switch (_selectedIndex) {
      0 => (settings.resetAppearance, 'сбросить вид'),
      2 => (playback.resetVideo, 'сбросить видео'),
      3 => (playback.resetAudio, 'сбросить аудио'),
      4 => (playback.resetSubtitles, 'сбросить субтитры'),
      5 => (playback.resetPlayback, 'сбросить воспроизведение'),
      _ => (null, null),
    };
    return Scaffold(
      backgroundColor: AppColors.background,
      body: AppBackScope(
        onBack: _back,
        child: SafeArea(
          child: SettingsLayout(
            sections: _sections,
            index: _selectedIndex,
            tabs: _tabController,
            scroll: _scroll,
            config: settings.config,
            onReset: reset.$1,
            resetLabel: reset.$2,
            resetEnabled: _selectedIndex != 0 || !settings.isAppearanceDefault,
            child: content,
          ),
        ),
      ),
    );
  }
}

class _AppearanceTab extends StatelessWidget {
  const _AppearanceTab({
    required this.settings,
    this.showThemes = false,
    this.transferringTheme = false,
    this.onImportTheme,
    this.onExportTheme,
    this.onRemoveTheme,
    this.onCreateTheme,
    this.onCloneTheme,
    this.onEditTheme,
  });

  final AppSettingsStore settings;
  final bool transferringTheme;
  final bool showThemes;
  final VoidCallback? onImportTheme;
  final VoidCallback? onExportTheme;
  final VoidCallback? onRemoveTheme;
  final VoidCallback? onCreateTheme;
  final VoidCallback? onCloneTheme;
  final VoidCallback? onEditTheme;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (showThemes) ...[
        ThemesSettings(
          settings: settings,
          busy: transferringTheme,
          onCreate: onCreateTheme,
          onClone: onCloneTheme,
          onEdit: onEditTheme,
          onImport: onImportTheme,
          onExport: onExportTheme,
          onRemove: onRemoveTheme,
        ),
      ],
      if (!showThemes) ...[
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
          title: 'масштабы интерфейса',
          subtitle: 'подберите комфортный размер и расстояния',
          icon: AppIcons.textT,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PreferenceSettingRow(
                title: 'размер текста',
                subtitle: 'дополняет системный размер шрифта',
                child: _AppearanceScaleChoices<AppTextSize>(
                  value: settings.textSize,
                  options: AppTextSize.values,
                  label: (size) => size.label,
                  onChanged: settings.setTextSize,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Divider(),
              ),
              PreferenceSettingRow(
                title: 'размер значков',
                subtitle: 'кнопки и навигация во всём приложении',
                child: _AppearanceScaleChoices<AppIconSize>(
                  value: settings.iconSize,
                  options: AppIconSize.values,
                  label: (size) => size.label,
                  onChanged: settings.setIconSize,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Divider(),
              ),
              PreferenceSettingRow(
                title: 'размер карточек аниме',
                subtitle: 'постеры в каталоге и библиотеке',
                child: _AppearanceScaleChoices<AnimeCardSize>(
                  value: settings.animeCardSize,
                  options: AnimeCardSize.values,
                  label: (size) => size.label,
                  onChanged: settings.setAnimeCardSize,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Divider(),
              ),
              PreferenceSettingRow(
                title: 'плотность интерфейса',
                subtitle: 'расстояния между элементами',
                child: _AppearanceScaleChoices<InterfaceDensity>(
                  value: settings.density,
                  options: InterfaceDensity.values,
                  label: (density) => density.label,
                  onChanged: settings.setDensity,
                ),
              ),
            ],
          ),
        ),
      ],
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

class _VideoTab extends StatelessWidget {
  const _VideoTab({required this.settings});
  final PlaybackSettingsStore settings;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [VideoPreferences(settings: settings)],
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
      _HealthCard(
        checking: checking,
        results: [...?health?.metadata, ...?health?.sources],
        onCheck: onCheckHealth,
      ),
      const SizedBox(height: 16),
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
      if (services.registry.enabledMetadata.length > 1) ...[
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
      ],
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
          if (index > 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 5),
              child: Divider(),
            ),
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
    color: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    clipBehavior: Clip.antiAlias,
    child: AppInkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 10, 0, 10),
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
                      fontSize: 14,
                      color: value ? AppColors.text : AppColors.textSoft,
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

class _ConfigFilesCard extends StatelessWidget {
  const _ConfigFilesCard({required this.settings});
  final AppSettingsStore settings;

  @override
  Widget build(BuildContext context) {
    final config = settings.config!;
    return ListenableBuilder(
      listenable: config,
      builder: (context, _) => ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        childrenPadding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
        initiallyExpanded: config.saveError != null,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: AppIcon(AppIcons.gear, size: 20, color: AppColors.textMuted),
        title: Text(
          'файлы приложения',
          style: TextStyle(fontSize: 13, color: AppColors.textSoft),
        ),
        subtitle: Text(
          config.files.isVirtual
              ? 'постоянное хранилище браузера'
              : 'расположение настроек и тем',
          style: preferenceHintStyle,
        ),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SelectableText(config.configPath, style: preferenceHintStyle),
              const SizedBox(height: 8),
              Text(
                'Темы: ${settings.themeRepository?.directory ?? 'themes'}',
                style: preferenceHintStyle,
              ),
              const SizedBox(height: 12),
              Text(
                config.saveError == null
                    ? 'Изменения автоматически записываются в config.json.'
                    : 'Не удалось сохранить config.json: ${config.saveError}',
                style: preferenceHintStyle.copyWith(
                  color: config.saveError == null
                      ? AppColors.textMuted
                      : AppColors.danger,
                ),
              ),
              if (config.recoveryMessage case final message?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(message, style: preferenceHintStyle),
                ),
              if (!config.files.isVirtual)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: config.files.directory),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('путь скопирован')),
                        );
                      }
                    },
                    icon: const AppIcon(AppIcons.squaresFour, size: 16),
                    label: const Text('скопировать путь к папке'),
                  ),
                ),
            ],
          ),
        ],
      ),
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
      _TransferSettingsCard(
        title: 'резервная копия',
        subtitle: 'библиотека, прогресс просмотра, настройки и темы',
        hint: 'При восстановлении можно объединить списки с текущими или заменить их.',
        icon: AppIcons.bookmark,
        busy: transferring,
        primary: true,
        exportLabel: 'сохранить копию',
        importLabel: 'восстановить из файла',
        exportKey: 'backup-export',
        importKey: 'backup-import',
        onExport: onExportBackup,
        onImport: onImportBackup,
      ),
      const SizedBox(height: 16),
      _TransferSettingsCard(
        title: 'перенос настроек',
        subtitle: 'оформление, плеер, источники и изображения',
        hint: 'Загрузка настроек сохраняет вашу библиотеку и прогресс. Пользовательские темы можно перенести в полной копии или отдельным CSS.',
        icon: AppIcons.gear,
        busy: transferringConfig,
        exportLabel: 'сохранить настройки',
        importLabel: 'загрузить настройки',
        exportKey: 'config-export',
        importKey: 'config-import',
        onExport: onExportConfig,
        onImport: onImportConfig,
      ),
      const SizedBox(height: 24),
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
      if (settings.config != null) ...[
        const SizedBox(height: 20),
        _ConfigFilesCard(settings: settings),
      ],
    ],
  );
}

class _TransferSettingsCard extends StatelessWidget {
  const _TransferSettingsCard({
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
  final String title,
      subtitle,
      hint,
      exportLabel,
      importLabel,
      exportKey,
      importKey;
  final IconData icon;
  final bool busy, primary;
  final VoidCallback onExport, onImport;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    title: title,
    subtitle: subtitle,
    icon: icon,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
        const SizedBox(height: 14),
        Text(hint, style: preferenceHintStyle),
      ],
    ),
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
        knownTheme?.name ??
        importedTheme?['name'] as String? ??
        'тема из файла';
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
                (
                  'источники',
                  '$enabledMetadata метаданных · $enabledSources видео',
                ),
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
                'Текущие настройки сохранятся в резервной копии. '
                'При ошибке загрузки они восстановятся автоматически.',
                style: preferenceHintStyle,
              ),
              if (!themeAvailable)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Выбранная тема не установлена. Сначала добавьте её в разделе «Темы».',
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

TextStyle get _bodyStyle => TextStyle(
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
