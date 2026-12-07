import 'dart:async';
import 'dart:convert';

import 'package:anishka/config/image_proxy.dart';
import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_config_store.dart';
import 'package:anishka/data/storage/settings_persistence.dart';
import 'package:anishka/data/storage/theme_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AnimeViewMode { grid, list }

enum AppTextSize {
  small('мелкий', 0.9),
  standard('обычный', 1),
  large('крупный', 1.15);

  const AppTextSize(this.label, this.scale);
  final String label;
  final double scale;
}

enum AppIconSize {
  small('маленькие', 0.85),
  standard('стандартные', 1),
  large('крупные', 1.2);

  const AppIconSize(this.label, this.scale);
  final String label;
  final double scale;
}

enum AnimeCardSize {
  compact('компактные', 0.85),
  standard('стандартные', 1),
  large('крупные', 1.2);

  const AnimeCardSize(this.label, this.scale);
  final String label;
  final double scale;
}

enum InterfaceDensity {
  compact('компактная', 0.8, -1),
  standard('стандартная', 1, 0),
  comfortable('просторная', 1.2, 1);

  const InterfaceDensity(this.label, this.scale, this.visualDensity);
  final String label;
  final double scale;
  final double visualDensity;
}

/// Device preferences, loaded before the first frame and shared by all pages.
class AppSettingsStore extends ChangeNotifier {
  AppSettingsStore(SharedPreferences prefs, {this.config, this.themeRepository})
    : _prefs = SettingsPersistence(prefs, config) {
    _load();
    config?.addListener(_onConfigChanged);
    themeRepository?.addListener(_onThemesChanged);
  }

  void _load() {
    _viewMode = AnimeViewMode.values.firstWhere(
      (value) => value.name == _prefs.getString(_viewKey),
      orElse: () => AnimeViewMode.grid,
    );
    _textSize = AppTextSize.values.firstWhere(
      (value) => value.name == _prefs.getString(_textKey),
      orElse: () => AppTextSize.standard,
    );
    _iconSize = AppIconSize.values.firstWhere(
      (value) => value.name == _prefs.getString(_iconSizeKey),
      orElse: () => AppIconSize.standard,
    );
    _animeCardSize = AnimeCardSize.values.firstWhere(
      (value) => value.name == _prefs.getString(_animeCardSizeKey),
      orElse: () => AnimeCardSize.standard,
    );
    _density = InterfaceDensity.values.firstWhere(
      (value) => value.name == _prefs.getString(_densityKey),
      orElse: () => InterfaceDensity.standard,
    );
    _holidayDecorations = _prefs.getBool(_holidayKey) ?? false;
    _customThemes = _readCustomThemes();
    final savedTheme = _prefs.getString(_themeKey);
    _themeId = _findTheme(savedTheme) == null
        ? AppThemeDefinition.graphite.id
        : savedTheme!;
    _proxyEnabled = _prefs.getBool(_proxyKey) ?? true;
    final savedProxy = _prefs.getString(_preferredProxyKey);
    _preferredProxy = ImageProxyConfig.proxies
        .where((proxy) => proxy.id == savedProxy)
        .firstOrNull
        ?.id;
    _applyProxy();
  }

  static const _viewKey = 'anishka.appearance.view.v1';
  static const _textKey = 'anishka.appearance.text.v1';
  static const _iconSizeKey = 'anishka.appearance.icons.v1';
  static const _animeCardSizeKey = 'anishka.appearance.cards.v1';
  static const _densityKey = 'anishka.appearance.density.v1';
  static const _holidayKey = 'anishka.appearance.holiday.v1';
  static const _themeKey = 'anishka.appearance.theme.v1';
  static const _customThemesKey = 'anishka.appearance.custom-themes.v1';
  static const _proxyKey = 'anishka.images.proxy.enabled.v1';
  static const _preferredProxyKey = 'anishka.images.proxy.preferred.v1';

  final SettingsPersistence _prefs;
  final AppConfigStore? config;
  final ThemeRepository? themeRepository;
  int _configRevision = 0;
  ThemePalette? _previewPalette;
  late AnimeViewMode _viewMode;
  late AppTextSize _textSize;
  late AppIconSize _iconSize;
  late AnimeCardSize _animeCardSize;
  late InterfaceDensity _density;
  late bool _holidayDecorations;
  late List<AppThemeDefinition> _customThemes;
  late String _themeId;
  late bool _proxyEnabled;
  String? _preferredProxy;

  AnimeViewMode get viewMode => _viewMode;
  AppTextSize get textSize => _textSize;
  AppIconSize get iconSize => _iconSize;
  AnimeCardSize get animeCardSize => _animeCardSize;
  InterfaceDensity get density => _density;
  bool get holidayDecorations => _holidayDecorations;
  String get themeId => _themeId;
  ThemePalette get themePalette => _previewPalette ?? selectedTheme.palette;
  AppThemeDefinition get selectedTheme => _findTheme(_themeId)!;
  List<AppThemeDefinition> get themes => [
    ...AppThemeDefinition.builtIns,
    ..._customThemes,
  ];
  bool get isAppearanceDefault =>
      _viewMode == AnimeViewMode.grid &&
      _textSize == AppTextSize.standard &&
      _iconSize == AppIconSize.standard &&
      _animeCardSize == AnimeCardSize.standard &&
      _density == InterfaceDensity.standard &&
      !_holidayDecorations &&
      _themeId == AppThemeDefinition.graphite.id;
  bool get proxyEnabled => _proxyEnabled;
  String? get preferredProxy => _preferredProxy;

  void setViewMode(AnimeViewMode value) {
    if (_viewMode == value) return;
    _viewMode = value;
    unawaited(_prefs.setString(_viewKey, value.name));
    notifyListeners();
  }

  void setTextSize(AppTextSize value) {
    if (_textSize == value) return;
    _textSize = value;
    unawaited(_prefs.setString(_textKey, value.name));
    notifyListeners();
  }

  void setIconSize(AppIconSize value) {
    if (_iconSize == value) return;
    _iconSize = value;
    unawaited(_prefs.setString(_iconSizeKey, value.name));
    notifyListeners();
  }

  void setAnimeCardSize(AnimeCardSize value) {
    if (_animeCardSize == value) return;
    _animeCardSize = value;
    unawaited(_prefs.setString(_animeCardSizeKey, value.name));
    notifyListeners();
  }

  void setDensity(InterfaceDensity value) {
    if (_density == value) return;
    _density = value;
    unawaited(_prefs.setString(_densityKey, value.name));
    notifyListeners();
  }

  void setHolidayDecorations(bool value) {
    if (_holidayDecorations == value) return;
    _holidayDecorations = value;
    unawaited(_prefs.setBool(_holidayKey, value));
    notifyListeners();
  }

  void resetAppearance() {
    setViewMode(AnimeViewMode.grid);
    setTextSize(AppTextSize.standard);
    setIconSize(AppIconSize.standard);
    setAnimeCardSize(AnimeCardSize.standard);
    setDensity(InterfaceDensity.standard);
    setHolidayDecorations(false);
    selectTheme(AppThemeDefinition.graphite.id);
  }

  bool selectTheme(String id) {
    if (_findTheme(id) != null) {
      if (_themeId == id) return true;
      _themeId = id;
      unawaited(_prefs.setString(_themeKey, id));
      notifyListeners();
      return true;
    }
    return false;
  }

  Future<bool> removeCustomTheme(String id) async {
    final index = _customThemes.indexWhere((theme) => theme.id == id);
    if (index < 0) return false;
    if (themeRepository case final repository?) {
      await repository.remove(id);
    } else {
      _customThemes.removeAt(index);
      await _persistCustomThemes();
    }
    if (_themeId == id) {
      _themeId = AppThemeDefinition.graphite.id;
      unawaited(_prefs.setString(_themeKey, _themeId));
    }
    notifyListeners();
    return true;
  }

  Future<AppThemeDefinition> importCssTheme({
    required String name,
    required String css,
  }) async {
    final palette = ThemePalette.parseCss(css);
    final id = ThemeRepository.themeIdFromCss(css);
    if (themeRepository case final repository?) {
      final theme = await repository.save(
        name: name,
        palette: palette,
        id: id,
        allowCreateId: true,
      );
      selectTheme(theme.id);
      await config?.flush();
      return theme;
    }
    return saveCustomTheme(name: name, palette: palette, id: id);
  }

  Future<AppThemeDefinition> saveCustomTheme({
    required String name,
    required ThemePalette palette,
    String? id,
  }) async {
    final cleanName = validateThemeName(name);
    if (id != null && !isCustomThemeId(id)) {
      throw const FormatException(
        'Встроенную тему можно сохранить как новую копию.',
      );
    }
    // The same validation applies to files and themes made in the editor.
    palette = ThemePalette.parseCss(palette.toCss());
    if (themeRepository case final repository?) {
      final theme = await repository.save(
        name: cleanName,
        palette: palette,
        id: id,
      );
      selectTheme(theme.id);
      await config?.flush();
      return theme;
    }
    final canonicalCss = palette.toCss();
    id ??= newThemeId();
    final theme = AppThemeDefinition(
      id: id,
      name: cleanName,
      palette: palette,
      css: canonicalCss,
      description: 'пользовательская тема',
      builtIn: false,
    );
    _customThemes.removeWhere((item) => item.id == id);
    _customThemes.add(theme);
    await _persistCustomThemes();
    selectTheme(id);
    return theme;
  }

  Future<void> restoreAppearance(Map<String, dynamic> appearance) async {
    validateAppearanceBackup(appearance);
    // Capture validated values before setters notify listeners or saving yields.
    final viewMode = AnimeViewMode.values.firstWhere(
      (value) => value.name == appearance['view'],
    );
    final textSize = AppTextSize.values.firstWhere(
      (value) => value.name == appearance['textSize'],
    );
    final iconSize = AppIconSize.values.firstWhere(
      (value) => value.name == appearance['iconSize'],
    );
    final cardSize = AnimeCardSize.values.firstWhere(
      (value) => value.name == appearance['cardSize'],
    );
    final density = InterfaceDensity.values.firstWhere(
      (value) => value.name == appearance['density'],
    );
    final holidayDecorations =
        appearance['holidayDecorations'] as bool? ?? false;
    final themeId = appearance['themeId'] as String;
    final themes = (appearance['customThemes'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(_themeFromJson)
        .toList();

    setViewMode(viewMode);
    setTextSize(textSize);
    setIconSize(iconSize);
    setAnimeCardSize(cardSize);
    setDensity(density);
    setHolidayDecorations(holidayDecorations);
    _customThemes = themes;
    await _persistCustomThemes();
    if (!selectTheme(themeId)) {
      throw const FormatException(
        'В резервной копии выбрана неизвестная тема.',
      );
    }
    notifyListeners();
  }

  static void validateAppearanceBackup(Map<String, dynamic> appearance) {
    const keys = {
      'view',
      'textSize',
      'iconSize',
      'cardSize',
      'density',
      'themeId',
      'customThemes',
    };
    if (!keys.every(appearance.containsKey) ||
        appearance.keys.any(
          (key) => !keys.contains(key) && key != 'holidayDecorations',
        ) ||
        (appearance.containsKey('holidayDecorations') &&
            appearance['holidayDecorations'] is! bool)) {
      throw const FormatException(
        'В резервной копии повреждены настройки внешнего вида.',
      );
    }

    _validateEnum(appearance['view'], AnimeViewMode.values);
    _validateEnum(appearance['textSize'], AppTextSize.values);
    _validateEnum(appearance['iconSize'], AppIconSize.values);
    _validateEnum(appearance['cardSize'], AnimeCardSize.values);
    _validateEnum(appearance['density'], InterfaceDensity.values);
    final rawThemes = appearance['customThemes'];
    if (rawThemes is! List) {
      throw const FormatException('Список пользовательских тем повреждён.');
    }
    final themeIds = AppThemeDefinition.builtIns
        .map((theme) => theme.id)
        .toSet();
    for (final item in rawThemes) {
      if (item is! Map) {
        throw const FormatException('Файл пользовательской темы повреждён.');
      }
      final theme = _themeFromJson(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
      if (!themeIds.add(theme.id)) {
        throw const FormatException(
          'В резервной копии повторяется пользовательская тема.',
        );
      }
    }
    if (appearance['themeId'] is! String ||
        !themeIds.contains(appearance['themeId'])) {
      throw const FormatException(
        'В резервной копии указана неизвестная тема.',
      );
    }
  }

  static List<AppThemeDefinition> themesFromBackup(
    Map<String, dynamic> appearance,
  ) {
    validateAppearanceBackup(appearance);
    return (appearance['customThemes'] as List)
        .map((item) => _themeFromJson((item as Map).cast<String, dynamic>()))
        .toList();
  }

  Map<String, Object?> toAppearanceJson() => {
    'view': _viewMode.name,
    'textSize': _textSize.name,
    'iconSize': _iconSize.name,
    'cardSize': _animeCardSize.name,
    'density': _density.name,
    'holidayDecorations': _holidayDecorations,
    'themeId': _themeId,
    'customThemes': _customThemes.map(_themeToJson).toList(),
  };

  Map<String, Object?> toImageSettingsJson() => {
    'proxyEnabled': _proxyEnabled,
    'preferredProxy': _preferredProxy,
  };

  void restoreImageSettings(Map<String, dynamic> settings) {
    final preferredProxy = settings['preferredProxy'] as String?;
    final proxyEnabled = settings['proxyEnabled'] as bool;
    setPreferredProxy(preferredProxy);
    setProxyEnabled(proxyEnabled);
  }

  AppThemeDefinition? _findTheme(String? id) {
    for (final theme in AppThemeDefinition.builtIns) {
      if (theme.id == id) return theme;
    }
    for (final theme in _customThemes) {
      if (theme.id == id) return theme;
    }
    return null;
  }

  List<AppThemeDefinition> _readCustomThemes() {
    if (themeRepository case final repository?) return repository.themes;
    final json = _prefs.getString(_customThemesKey);
    if (json == null || json.isEmpty) return [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) return [];
      final themes = <AppThemeDefinition>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          themes.add(_themeFromJson(item.cast<String, dynamic>()));
        } on FormatException {
          continue;
        }
      }
      return themes;
    } on FormatException {
      return [];
    }
  }

  static AppThemeDefinition _themeFromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final css = json['css'];
    final id = json['id'];
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > 48 ||
        css is! String ||
        !isCustomThemeId(id)) {
      throw const FormatException(
        'Не удалось прочитать пользовательскую тему.',
      );
    }
    final palette = ThemePalette.parseCss(css);
    final canonicalCss = palette.toCss();
    return AppThemeDefinition(
      id: id as String,
      name: validateThemeName(name),
      palette: palette,
      css: canonicalCss,
      description: 'пользовательская тема из CSS',
      builtIn: false,
    );
  }

  Map<String, Object?> _themeToJson(AppThemeDefinition theme) => {
    'id': theme.id,
    'name': theme.name,
    'css': theme.css,
  };

  Future<void> _persistCustomThemes() async {
    if (themeRepository case final repository?) {
      await repository.restore(_customThemes);
    } else {
      await _prefs.setString(
        _customThemesKey,
        jsonEncode(_customThemes.map(_themeToJson).toList()),
      );
    }
  }

  /// Applies a temporary palette across the app without saving the selection.
  /// Cleanup during widget disposal can defer notification until the tree unlocks.
  void previewTheme(ThemePalette? palette, {bool deferNotification = false}) {
    if (identical(_previewPalette, palette)) return;
    _previewPalette = palette;
    if (deferNotification) {
      scheduleMicrotask(() {
        if (hasListeners) notifyListeners();
      });
    } else {
      notifyListeners();
    }
  }

  void _onConfigChanged() {
    if (_configRevision == config!.revision) return;
    _configRevision = config!.revision;
    _load();
    notifyListeners();
  }

  void _onThemesChanged() {
    final selectedId = _themeId;
    _customThemes = themeRepository!.themes;
    if (_findTheme(selectedId) == null) {
      _themeId = AppThemeDefinition.graphite.id;
      unawaited(_prefs.setString(_themeKey, _themeId));
    }
    notifyListeners();
  }

  @override
  void dispose() {
    config?.removeListener(_onConfigChanged);
    themeRepository?.removeListener(_onThemesChanged);
    super.dispose();
  }

  static void _validateEnum<T>(Object? raw, List<T> values) {
    if (raw is! String ||
        !values.any((value) => value is Enum && value.name == raw)) {
      throw const FormatException(
        'В резервной копии обнаружена неизвестная настройка.',
      );
    }
  }

  void setProxyEnabled(bool value) {
    if (_proxyEnabled == value) return;
    _proxyEnabled = value;
    _applyProxy();
    unawaited(_prefs.setBool(_proxyKey, value));
    notifyListeners();
  }

  void setPreferredProxy(String? value) {
    if (value != null &&
        !ImageProxyConfig.proxies.any((proxy) => proxy.id == value)) {
      return;
    }
    if (_preferredProxy == value) return;
    _preferredProxy = value;
    _applyProxy();
    unawaited(
      value == null
          ? _prefs.remove(_preferredProxyKey)
          : _prefs.setString(_preferredProxyKey, value),
    );
    notifyListeners();
  }

  void _applyProxy() {
    ImageProxyConfig.enabled = _proxyEnabled;
    ImageProxyConfig.preferredProxy = ImageProxyConfig.proxies
        .where((proxy) => proxy.id == _preferredProxy)
        .firstOrNull;
  }
}
