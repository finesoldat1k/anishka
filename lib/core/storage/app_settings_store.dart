import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/image_proxy.dart';
import '../theme/app_colors.dart';
import '../theme/theme_palette.dart';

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
  AppSettingsStore(this._prefs) {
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
    _customThemes = _readCustomThemes();
    final savedTheme = _prefs.getString(_themeKey);
    _themeId = _findTheme(savedTheme) == null
        ? AppThemeDefinition.graphite.id
        : savedTheme!;
    AppColors.activate(selectedTheme.palette);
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
  static const _themeKey = 'anishka.appearance.theme.v1';
  static const _customThemesKey = 'anishka.appearance.custom-themes.v1';
  static const _proxyKey = 'anishka.images.proxy.enabled.v1';
  static const _preferredProxyKey = 'anishka.images.proxy.preferred.v1';

  final SharedPreferences _prefs;
  late AnimeViewMode _viewMode;
  late AppTextSize _textSize;
  late AppIconSize _iconSize;
  late AnimeCardSize _animeCardSize;
  late InterfaceDensity _density;
  late List<AppThemeDefinition> _customThemes;
  late String _themeId;
  late bool _proxyEnabled;
  String? _preferredProxy;

  AnimeViewMode get viewMode => _viewMode;
  AppTextSize get textSize => _textSize;
  AppIconSize get iconSize => _iconSize;
  AnimeCardSize get animeCardSize => _animeCardSize;
  InterfaceDensity get density => _density;
  String get themeId => _themeId;
  ThemePalette get themePalette => selectedTheme.palette;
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

  void resetAppearance() {
    setViewMode(AnimeViewMode.grid);
    setTextSize(AppTextSize.standard);
    setIconSize(AppIconSize.standard);
    setAnimeCardSize(AnimeCardSize.standard);
    setDensity(InterfaceDensity.standard);
    selectTheme(AppThemeDefinition.graphite.id);
  }

  bool selectTheme(String id) {
    if (_findTheme(id) case final theme?) {
      if (_themeId == id) return true;
      _themeId = id;
      AppColors.activate(theme.palette);
      unawaited(_prefs.setString(_themeKey, id));
      notifyListeners();
      return true;
    }
    return false;
  }

  bool removeCustomTheme(String id) {
    final index = _customThemes.indexWhere((theme) => theme.id == id);
    if (index < 0) return false;
    _customThemes.removeAt(index);
    _persistCustomThemes();
    if (_themeId == id) {
      _themeId = AppThemeDefinition.graphite.id;
      AppColors.activate(AppThemeDefinition.graphite.palette);
      unawaited(_prefs.setString(_themeKey, _themeId));
    }
    notifyListeners();
    return true;
  }

  AppThemeDefinition importCssTheme({
    required String name,
    required String css,
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 48) {
      throw const FormatException(
        'Укажите название темы длиной до 48 символов.',
      );
    }
    final palette = ThemePalette.parseCss(css);
    final canonicalCss = palette.toCss();
    final id = 'custom-${_stableHash(canonicalCss)}';
    final theme = AppThemeDefinition(
      id: id,
      name: cleanName,
      palette: palette,
      css: canonicalCss,
      description: 'пользовательская тема из CSS',
      builtIn: false,
    );
    _customThemes.removeWhere((item) => item.id == id);
    if (_customThemes.length >= 12) {
      throw const FormatException(
        'Можно сохранить не более 12 пользовательских тем.',
      );
    }
    _customThemes.add(theme);
    _persistCustomThemes();
    selectTheme(id);
    return theme;
  }

  void restoreAppearance(Map<String, dynamic> appearance) {
    validateAppearanceBackup(appearance);
    setViewMode(
      AnimeViewMode.values.firstWhere(
        (value) => value.name == appearance['view'],
      ),
    );
    setTextSize(
      AppTextSize.values.firstWhere(
        (value) => value.name == appearance['textSize'],
      ),
    );
    setIconSize(
      AppIconSize.values.firstWhere(
        (value) => value.name == appearance['iconSize'],
      ),
    );
    setAnimeCardSize(
      AnimeCardSize.values.firstWhere(
        (value) => value.name == appearance['cardSize'],
      ),
    );
    setDensity(
      InterfaceDensity.values.firstWhere(
        (value) => value.name == appearance['density'],
      ),
    );

    final themes = (appearance['customThemes'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(_themeFromJson)
        .toList();
    _customThemes = themes;
    _persistCustomThemes();
    final themeId = appearance['themeId'] as String;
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
    if (appearance.length != keys.length ||
        !keys.every(appearance.containsKey)) {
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
    if (rawThemes is! List || rawThemes.length > 12) {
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

  Map<String, Object?> toAppearanceJson() => {
    'view': _viewMode.name,
    'textSize': _textSize.name,
    'iconSize': _iconSize.name,
    'cardSize': _animeCardSize.name,
    'density': _density.name,
    'themeId': _themeId,
    'customThemes': _customThemes.map(_themeToJson).toList(),
  };

  Map<String, Object?> toImageSettingsJson() => {
    'proxyEnabled': _proxyEnabled,
    'preferredProxy': _preferredProxy,
  };

  void restoreImageSettings(Map<String, dynamic> settings) {
    setPreferredProxy(settings['preferredProxy'] as String?);
    setProxyEnabled(settings['proxyEnabled'] as bool);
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
    final json = _prefs.getString(_customThemesKey);
    if (json == null || json.isEmpty) return [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List || decoded.length > 12) return [];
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
        id is! String) {
      throw const FormatException(
        'Не удалось прочитать пользовательскую тему.',
      );
    }
    final palette = ThemePalette.parseCss(css);
    final canonicalCss = palette.toCss();
    if (id != 'custom-${_stableHash(canonicalCss)}') {
      throw const FormatException(
        'Идентификатор пользовательской темы повреждён.',
      );
    }
    return AppThemeDefinition(
      id: id,
      name: name,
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

  void _persistCustomThemes() {
    unawaited(
      _prefs.setString(
        _customThemesKey,
        jsonEncode(_customThemes.map(_themeToJson).toList()),
      ),
    );
  }

  static String _stableHash(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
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
