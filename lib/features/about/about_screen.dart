import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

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
import 'settings_disclosure.dart';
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
      'каталог, размеры текста и плотность интерфейса.',
    ),
    (
      AppIcons.sparkle,
      'темы',
      'выберите палитру или создайте свою в редакторе.',
    ),
    (AppIcons.video, 'видео', 'качество, декодирование и запас видео.'),
    (
      AppIcons.speakerHigh,
      'аудио',
      'громкость и предпочтительный язык озвучки.',
    ),
    (
      AppIcons.subtitles,
      'субтитры',
      'предпочтительный язык и отключение субтитров.',
    ),
    (
      AppIcons.play,
      'воспроизведение',
      'пропуск заставки и переход к следующим сериям.',
    ),
    (
      AppIcons.images,
      'данные',
      'резервные копии, хранение и загрузка изображений.',
    ),
    (AppIcons.info, 'о приложении', 'об анишке, ваших данных и источниках.'),
  ];
  CacheStats _stats = CacheStats.empty;
  bool _loadingStats = true;
  bool _clearing = false;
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
      SnackBar(
        content: Text(message.toLowerCase()),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  AppBackupService _backupService() => AppBackupService(
    library: context.read<LibraryStore>(),
    appearance: context.read<AppSettingsStore>(),
    playback: context.read<PlaybackSettingsStore>(),
    services: context.read<AppServices>(),
  );

  String _fileError(Object error) => switch (error) {
    FormatException(:final message) => message.toLowerCase(),
    UnsupportedError() => 'выбор файлов недоступен на этой платформе',
    _ => userMessage(error).toLowerCase(),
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
          'библиотека слишком велика для одного файла резервной копии.',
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
        throw const FormatException('файл резервной копии превышает 8 мб.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > maxBackupBytes) {
        throw const FormatException('файл резервной копии превышает 8 мб.');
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
              'текущие списки и прогресс просмотра будут заменены данными файла. '
              'настройки приложения также будут восстановлены из копии.',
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
        dialogTitle: 'выбрать конфигурацию анишки',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return;
      final length = await file.length();
      if (length != null && length > maxBackupBytes) {
        throw const FormatException('файл конфигурации превышает 8 мб.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > maxBackupBytes) {
        throw const FormatException('файл конфигурации превышает 8 мб.');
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
        dialogTitle: 'выбрать css-тему',
        type: FileType.custom,
        allowedExtensions: const ['css'],
      );
      if (file == null) return;
      final length = await file.length();
      if (length != null && length > 64 * 1024) {
        throw const FormatException('файл темы превышает 64 кб.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 64 * 1024) {
        throw const FormatException('файл темы превышает 64 кб.');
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
        dialogTitle: 'экспортировать css-тему',
        fileName: '${theme.id}.css',
        bytes: Uint8List.fromList(utf8.encode(css)),
        mimeType: 'text/css',
      );
      if (!mounted || output == null) return;
      _showSnack('css-тема сохранена');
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
        content: Text(
          'тема «${theme.name.toLowerCase()}» будет удалена с этого устройства.',
        ),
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
      6 => _DataTab(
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
                  scale: (size) => size.scale,
                  scaleText: true,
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
                  scale: (size) => size.scale,
                  preview: (size) => Icon(AppIcons.gear, size: 18 * size.scale),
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
                  scale: (size) => size.scale,
                  preview: (size) => Container(
                    width: 14 * size.scale,
                    height: 20 * size.scale,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: .15),
                      border: Border.all(color: AppColors.textMuted),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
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
                  scale: (density) => density.scale,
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
    required this.scale,
    required this.onChanged,
    this.preview,
    this.scaleText = false,
  });

  final T value;
  final List<T> options;
  final String Function(T value) label;
  final double Function(T value) scale;
  final ValueChanged<T> onChanged;
  final Widget Function(T value)? preview;
  final bool scaleText;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final option in options)
        PreferenceChip(
          key: ValueKey('appearance-scale-${T.toString()}-$option'),
          label: label(option),
          leading: preview?.call(option),
          fontSize: 12 * (scaleText ? scale(option) : 1),
          padding: EdgeInsets.symmetric(
            horizontal: 10 * scale(option),
            vertical: 8 * scale(option),
          ),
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

class _ConfigFilesCard extends StatelessWidget {
  const _ConfigFilesCard({required this.settings});
  final AppSettingsStore settings;

  @override
  Widget build(BuildContext context) {
    final config = settings.config!;
    return ListenableBuilder(
      listenable: config,
      builder: (context, _) => SettingsDisclosure(
        key: const ValueKey('app-files'),
        title: 'файлы приложения',
        subtitle: config.saveError == null
            ? config.files.isVirtual
                  ? 'постоянное хранилище браузера'
                  : 'настройки, резервный файл и папка тем'
            : 'не удалось сохранить настройки',
        icon: AppIcons.gear,
        warning: config.saveError != null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsFilePath(
              label: 'настройки',
              path: config.configPath,
              isVirtual: config.files.isVirtual,
            ),
            const SizedBox(height: 8),
            SettingsFilePath(
              label: 'копия перед импортом',
              path: config.backupPath,
              isVirtual: config.files.isVirtual,
            ),
            if (settings.themeRepository case final repository?) ...[
              const SizedBox(height: 8),
              SettingsFilePath(
                label: 'папка тем',
                path: repository.directory,
                isDirectory: true,
                isVirtual: repository.files.isVirtual,
              ),
            ],
            const SizedBox(height: 12),
            Text(
              config.files.isVirtual
                  ? 'эти файлы находятся в браузере. для переноса используйте экспорт настроек или резервную копию.'
                  : 'config.json.bak содержит настройки до последнего импорта. темы хранятся отдельно в папке themes.',
              style: preferenceHintStyle,
            ),
            if (config.saveError case final error?) ...[
              const SizedBox(height: 10),
              Text(
                'ошибка записи: $error',
                style: preferenceHintStyle.copyWith(color: AppColors.danger),
              ),
            ],
            if (config.recoveryMessage case final message?) ...[
              const SizedBox(height: 8),
              Text(message.toLowerCase(), style: preferenceHintStyle),
            ],
          ],
        ),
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
      LayoutBuilder(
        builder: (context, constraints) {
          final cards = [
            _TransferSettingsCard(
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
            _TransferSettingsCard(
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
        Text(hint, style: preferenceHintStyle),
        const SizedBox(height: 18),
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
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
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
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.background.withValues(alpha: .4),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '1.0.0',
                          style: preferenceHintStyle.copyWith(fontSize: 10.5),
                        ),
                      ),
                    ],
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
        subtitle: 'каталог и все доступные видеобиблиотеки',
        icon: AppIcons.broadcast,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('каталог и метаданные', style: _sourceGroupStyle),
            const SizedBox(height: 8),
            _SourceGrid(
              sources: const [
                (
                  name: 'shikimori',
                  role: 'каталог, поиск и кадры',
                  url: 'https://shikimori.io',
                ),
                (
                  name: 'anilist',
                  role: 'постеры и метаданные',
                  url: 'https://anilist.co',
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text('видеобиблиотеки', style: _sourceGroupStyle),
            const SizedBox(height: 8),
            _SourceGrid(
              sources: const [
                (
                  name: 'anilibria',
                  role: 'озвучка и hls-серии',
                  url: 'https://anilibria.top',
                ),
                (
                  name: 'yani',
                  role: 'агрегатор студий и серий',
                  url: 'https://yani.tv',
                ),
                (
                  name: 'kodik',
                  role: 'озвучки и hls-потоки',
                  url: 'https://kodik.info',
                ),
                (
                  name: 'hdrezka',
                  role: 'озвучки, сериалы и фильмы',
                  url: 'https://hdrezka-home.tv',
                ),
                (
                  name: 'animevost',
                  role: 'озвучка и mp4-серии',
                  url: 'https://animevost.org',
                ),
                (
                  name: 'sameband',
                  role: 'озвучка sameband studio',
                  url: 'https://sameband.studio',
                ),
                (
                  name: 'sibnet',
                  role: 'видеохостинг и поиск',
                  url: 'https://video.sibnet.ru',
                ),
                (
                  name: 'anilib.me',
                  role: 'озвучка animelib',
                  url: 'https://animelib.org',
                ),
              ],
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
          'все видеобиблиотеки доступны сразу, а часто выбранные поднимаются выше в списке озвучек.',
          style: _bodyStyle,
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'разработка',
        icon: AppIcons.buildings,
        child: _SourceGrid(
          sources: const [
            (
              name: 'flutter',
              role: 'единый интерфейс',
              url: 'https://flutter.dev',
            ),
            (
              name: 'media_kit',
              role: 'воспроизведение видео',
              url: 'https://github.com/media-kit/media-kit',
            ),
            (
              name: 'go_router',
              role: 'навигация',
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
  Widget build(BuildContext context) => Material(
    color: AppColors.backgroundLift.withValues(alpha: .5),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: AppInkWell(
      onTap: _open,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.planned.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                name.characters.first.toLowerCase(),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.planned,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.toLowerCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    role.toLowerCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: preferenceHintStyle.copyWith(fontSize: 10.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppIcon(
              AppIcons.arrowSquareOut,
              size: 15,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    ),
  );
}

TextStyle get _sourceGroupStyle => TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.w600,
  letterSpacing: .2,
  color: AppColors.textMuted,
);

class _SourceGrid extends StatelessWidget {
  const _SourceGrid({required this.sources});
  final List<({String name, String role, String url})> sources;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = ((constraints.maxWidth + 10) / (250 * scale + 10))
          .floor()
          .clamp(1, 3);
      final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          for (final source in sources)
            SizedBox(
              width: width,
              child: _SourceRow(
                name: source.name,
                role: source.role,
                url: source.url,
              ),
            ),
        ],
      );
    },
  );
}
