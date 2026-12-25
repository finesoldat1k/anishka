import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_backup_service.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/app_page.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
import 'package:anishka/ui/settings/view_models/settings_view_model.dart';
import 'package:anishka/ui/settings/widgets/backup_preview_dialog.dart';
import 'package:anishka/ui/settings/widgets/config_preview_dialog.dart';
import 'package:anishka/ui/settings/widgets/settings_content.dart';
import 'package:anishka/ui/settings/widgets/settings_layout.dart';
import 'package:anishka/ui/settings/widgets/settings_sections.dart';
import 'package:anishka/ui/settings/widgets/setup_shortcut.dart';
import 'package:anishka/ui/settings/widgets/theme_editor.dart';
import 'package:anishka/ui/settings/widgets/theme_import_preview_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final TabController _tabController;
  final ScrollController _scroll = AppWheelScrollController();
  int _selectedIndex = 0;
  late final SettingsViewModel _model;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: settingsSections.length,
      vsync: this,
    );
    _tabController.addListener(_changeSection);
    WidgetsBinding.instance.addObserver(this);
    final services = context.read<AppServices>();
    final settings = context.read<AppSettingsStore>();
    _model = SettingsViewModel(
      services: services,
      settings: settings,
      backup: AppBackupService(
        library: context.read<LibraryStore>(),
        appearance: settings,
        playback: context.read<PlaybackSettingsStore>(),
        services: services,
      ),
    )..addListener(_showNotice);
    _model.refreshStats();
  }

  @override
  void dispose() {
    _model.dispose();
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

  void _showNotice() {
    final message = _model.takeNotice();
    if (message != null && mounted) _showSnack(message);
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message.toLowerCase()),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _importBackup() => _model.importBackup(
    chooseMode: (preview) => showDialog<BackupImportMode>(
      context: context,
      builder: (context) => BackupPreviewDialog(preview: preview),
    ),
    confirmReplace: () async =>
        await showDialog<bool>(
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
        ) ==
        true,
  );

  Future<void> _importConfig() => _model.importConfig(
    confirm: (preview) async =>
        await showDialog<bool>(
          context: context,
          builder: (context) => ConfigPreviewDialog(preview: preview),
        ) ==
        true,
  );

  Future<void> _importTheme() => _model.importTheme(
    chooseName: (theme) => showDialog<String>(
      context: context,
      builder: (context) => ThemeImportPreviewDialog(
        initialName: theme.name,
        palette: theme.palette,
      ),
    ),
  );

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
    await _model.removeTheme(theme.id);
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) => _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final settings = context.watch<AppSettingsStore>();
    final services = context.watch<AppServices>();
    final playback = context.watch<PlaybackSettingsStore>();
    final reset = switch (_selectedIndex) {
      0 => (settings.resetAppearance, 'сбросить вид'),
      2 => (playback.resetVideo, 'сбросить видео'),
      3 => (playback.resetAudio, 'сбросить аудио'),
      4 => (playback.resetSubtitles, 'сбросить субтитры'),
      5 => (playback.resetPlayback, 'сбросить воспроизведение'),
      _ => (null, null),
    };
    final resetEnabled = switch (_selectedIndex) {
      0 => !settings.isAppearanceDefault,
      2 => !playback.isVideoDefault,
      3 => !playback.isAudioDefault,
      4 => !playback.isSubtitlesDefault,
      5 => !playback.isPlaybackDefault,
      _ => false,
    };
    return DiscordActivityScope(
      activity: DiscordActivity.settings(settingsSections[_selectedIndex].$2),
      child: AppPage(
        onBack: _back,
        child: RightEdgeScrollbarScope(
          child: SafeArea(
            child: SettingsLayout(
              sections: settingsSections,
              index: _selectedIndex,
              tabs: _tabController,
              scroll: _scroll,
              onReset: reset.$1,
              resetLabel: reset.$2,
              resetEnabled: resetEnabled,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_selectedIndex == 0) ...[
                    SetupShortcut(onPressed: () => context.push('/welcome')),
                    const SizedBox(height: 12),
                  ],
                  SettingsContent(
                    index: _selectedIndex,
                    settings: settings,
                    playback: playback,
                    services: services,
                    stats: _model.stats,
                    loadingStats: _model.loadingStats,
                    clearing: _model.clearing,
                    transferringData: _model.transferringData,
                    transferringConfig: _model.transferringConfig,
                    transferringTheme: _model.transferringTheme,
                    transferringSourceModule: _model.transferringSourceModule,
                    onClearCache: _model.clearCache,
                    onExportBackup: _model.exportBackup,
                    onImportBackup: _importBackup,
                    onImportConfig: _importConfig,
                    onExportConfig: _model.exportConfig,
                    onImportTheme: _importTheme,
                    onExportTheme: _model.exportTheme,
                    onRemoveTheme: _removeSelectedTheme,
                    onCreateTheme: () => _editTheme(create: true),
                    onCloneTheme: _editTheme,
                    onEditTheme: () => _editTheme(edit: true),
                    onImportSourceModule: _model.importSourceModule,
                    onRemoveSourceModule: _model.removeSourceModule,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
